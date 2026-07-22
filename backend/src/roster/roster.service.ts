import { BadRequestException, Injectable } from '@nestjs/common';
import * as XLSX from 'xlsx';
import { PrismaService } from '../prisma/prisma.service';
import { NotificationsService } from '../notifications/notifications.service';

type ParsedRow = {
  wing?: string;
  flatNo: string;
  surname?: string;
  firstName?: string;
  middleName?: string;
  mobile?: string;
  email?: string;
};

@Injectable()
export class RosterService {
  constructor(
    private prisma: PrismaService,
    private notify: NotificationsService,
  ) {}

  /**
   * Parse the fixed-format Society Roster (xlsx/csv). Tolerant of the template's
   * title/instruction rows: it locates the header row (contains "Flat"), maps
   * columns by name, and skips the REQUIRED/label sub-row and blank rows.
   */
  private parse(buffer: Buffer): { rows: ParsedRow[]; skipped: number } {
    const wb = XLSX.read(buffer, { type: 'buffer' });
    const ws = wb.Sheets[wb.SheetNames[0]];
    if (!ws) throw new BadRequestException('No sheet found in the file');
    const grid: any[][] = XLSX.utils.sheet_to_json(ws, { header: 1, blankrows: false });

    // The header row has BOTH a Flat and a Surname/Owner column — this avoids
    // matching the instruction text ("one row per flat") that also contains "flat".
    let h = grid.findIndex(
      (r: any) => r.some((c: any) => /flat/i.test(String(c))) &&
             r.some((c: any) => /surname|owner/i.test(String(c))),
    );
    if (h < 0) h = grid.findIndex((r: any) => r.some((c: any) => /flat\s*no/i.test(String(c))));
    if (h < 0) throw new BadRequestException('Could not find the header row (expected "Flat No." + "Owner Surname" columns)');

    const header = grid[h].map((c) => String(c).toLowerCase());
    const col = (re: RegExp) => header.findIndex((c) => re.test(c));
    const idx = {
      wing: col(/wing|building/),
      flat: col(/flat/),
      surname: col(/surname/),
      first: col(/first/),
      middle: col(/middle/),
      mobile: col(/mobile/),
      email: col(/email/),
    };

    const rows: ParsedRow[] = [];
    let skipped = 0;
    for (let r = h + 1; r < grid.length; r++) {
      const row = grid[r];
      const flat = row[idx.flat];
      const flatStr = String(flat ?? '').trim();
      if (!flatStr) continue;
      if (/required|optional|auto|office/i.test(flatStr)) continue; // label sub-row
      const surname = this.s(row[idx.surname]);
      const firstName = this.s(row[idx.first]);
      // Skip the template's built-in sample row.
      if (surname === 'Patil' && firstName === 'Ramesh' && flatStr === '101') continue;
      rows.push({
        wing: this.s(row[idx.wing]),
        flatNo: flatStr,
        surname,
        firstName,
        middleName: this.s(row[idx.middle]),
        mobile: this.s(row[idx.mobile])?.replace(/\D/g, ''),
        email: this.s(row[idx.email]),
      });
    }
    return { rows, skipped };
  }

  private s(v: any): string | undefined {
    const t = String(v ?? '').trim();
    return t.length ? t : undefined;
  }

  private fullName(r: ParsedRow): string {
    return [r.firstName, r.middleName, r.surname].filter(Boolean).join(' ').trim() || r.flatNo;
  }

  /** Import a roster file: create/refresh Unit + owner Person + owner AppUser per row. */
  async import(societyId: string, file: Express.Multer.File, uploadedBy?: string) {
    if (!file?.buffer) throw new BadRequestException('No file uploaded');
    const society = await this.prisma.society.findUnique({ where: { id: societyId } });
    if (!society) throw new BadRequestException('Unknown societyId');

    const { rows } = this.parse(file.buffer);
    const errors: { row: number; reason: string }[] = [];
    let flats = 0;
    let logins = 0;

    for (let i = 0; i < rows.length; i++) {
      const r = rows[i];
      try {
        const name = this.fullName(r);
        await this.prisma.unit.upsert({
          where: { societyId_wing_flatNo: { societyId, wing: r.wing ?? '', flatNo: r.flatNo } },
          create: { societyId, wing: r.wing ?? '', flatNo: r.flatNo, ownerName: name, ownerMobile: r.mobile },
          update: { ownerName: name, ownerMobile: r.mobile },
        });
        flats++;

        const person = await this.prisma.person.create({
          data: {
            surname: r.surname, firstName: r.firstName, middleName: r.middleName,
            name, mobile: r.mobile, email: r.email,
          },
        });

        if (r.mobile && /^[0-9]{10}$/.test(r.mobile)) {
          await this.prisma.appUser.upsert({
            where: { phone: r.mobile },
            create: { phone: r.mobile, email: r.email, role: 'OWNER', status: 'INVITED', personId: person.id, societyId },
            update: { personId: person.id, email: r.email, societyId },
          });
          logins++;
          await this.notify.sendInvite({ phone: r.mobile, email: r.email }, society.name);
        } else {
          errors.push({ row: i + 1, reason: 'Missing/invalid mobile — no login created' });
        }
      } catch (e: any) {
        errors.push({ row: i + 1, reason: e?.message ?? 'row failed' });
      }
    }

    const record = await this.prisma.rosterImport.create({
      data: {
        societyId, source: file.originalname?.endsWith('.csv') ? 'csv' : 'xlsx',
        uploadedBy, rows: rows.length, status: 'DONE',
        errorLog: errors.length ? errors : undefined,
      },
    });

    return { importId: record.id, totalRows: rows.length, flats, created: logins, errors };
    // TODO (P1): send invite (email/WhatsApp/SMS) to each new AppUser here.
  }

  imports(societyId: string) {
    return this.prisma.rosterImport.findMany({
      where: { societyId }, orderBy: { uploadedAt: 'desc' },
    });
  }

  /** Member / pending / non-member view: one row per flat, with the latest case. */
  async membersView(societyId: string) {
    const units = await this.prisma.unit.findMany({
      where: { societyId },
      include: {
        memberships: {
          where: { NOT: { status: 'CEASED' } },
          include: { person: true, cases: { orderBy: { updatedAt: 'desc' }, take: 1 } },
        },
      },
      orderBy: [{ wing: 'asc' }, { flatNo: 'asc' }],
    });
    return units.map((u: any) => {
      const cur = u.memberships.find((m: any) => m.status === 'CURRENT');
      const draft = u.memberships.find((m: any) => m.status === 'DRAFT');
      const m = cur ?? draft;
      const kase = m?.cases?.[0];
      return {
        unitId: u.id,
        wing: u.wing,
        flatNo: u.flatNo,
        owner: m?.person?.name ?? u.ownerName,
        mobile: u.ownerMobile,
        status: cur ? 'MEMBER' : draft ? 'PENDING' : 'NON_MEMBER',
        isMember: !!cur,
        type: cur?.type ?? null,
        memberNo: cur?.memberNo ?? null,
        membershipId: m?.id ?? null,
        caseId: kase?.id ?? null,
        caseType: kase?.caseType ?? null,
        caseState: kase?.state ?? null,
      };
    });
  }
}
