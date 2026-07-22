import { BadRequestException, Injectable } from '@nestjs/common';
import * as XLSX from 'xlsx';
import { PrismaService } from '../prisma/prisma.service';
import { NotificationsService } from '../notifications/notifications.service';

type ParsedRow = {
  wing: string;
  flatNo: string;
  owner: string;         // Name1 (1st owner) — full name (Marathi/English)
  coOwners: string[];    // Name2..Name4 (joint owners)
  byelaws: boolean;      // "Byelaws Sign Y/N"
  mobile?: string;       // merged from the intake form
  email?: string;
};

@Injectable()
export class RosterService {
  constructor(
    private prisma: PrismaService,
    private notify: NotificationsService,
  ) {}

  /**
   * Parse the office member list: a workbook with ONE SHEET PER WING
   * (columns: Building No., Flat No., Name1..Name4, Byelaws Sign Y/N) plus an
   * optional "Form Responses" intake sheet (Mobile, Email, Wing, Flat) whose
   * contacts are merged onto the matching flats. Names may be Marathi or English.
   */
  private parse(buffer: Buffer): { rows: ParsedRow[] } {
    const wb = XLSX.read(buffer, { type: 'buffer' });
    const S = (v: any) => String(v ?? '').trim();
    const flatNorm = (v: any) => S(v).replace(/\.0$/, '');
    const wingNorm = (v: any) => S(v).toUpperCase().replace(/\s+/g, '').replace(/WING$/, '');
    const digits = (v: any) => S(v).replace(/\D/g, '');
    const first10 = (v: any) => { const m = digits(v).match(/\d{10}/); return m ? m[0] : undefined; };

    // Contacts keyed by wing|flat, harvested from the intake "Form Responses" sheet.
    const contacts = new Map<string, { mobile?: string; email?: string }>();
    const parseForm = (grid: any[][]) => {
      const head = (grid[0] || []).map((c: any) => S(c).toLowerCase());
      const ci = (re: RegExp) => head.findIndex((c: string) => re.test(c));
      const cMob = ci(/mobile/), cEmail = ci(/email/), cWing = ci(/wing|building/), cFlat = ci(/flat/);
      if (cWing < 0 || cFlat < 0) return;
      for (let r = 1; r < grid.length; r++) {
        const row = grid[r]; const w = wingNorm(row[cWing]), f = flatNorm(row[cFlat]);
        if (!w || !f) continue;
        const key = `${w}|${f}`;
        if (!contacts.has(key)) contacts.set(key, { mobile: first10(row[cMob]), email: S(row[cEmail]) || undefined });
      }
    };
    const findHeader = (rows: any[][]) => {
      for (let i = 0; i < Math.min(rows.length, 6); i++) {
        const j = (rows[i] || []).map((c: any) => S(c).toLowerCase());
        if (j.some((c: string) => c.includes('flat')) && j.some((c: string) => c === 'name1' || c.includes('name'))) {
          return { idx: i, cols: j };
        }
      }
      return null;
    };

    const rows: ParsedRow[] = [];
    for (const name of wb.SheetNames) {
      const grid: any[][] = XLSX.utils.sheet_to_json(wb.Sheets[name], { header: 1, defval: '' });
      if (/form\s*response/i.test(name)) { parseForm(grid); continue; }
      const h = findHeader(grid); if (!h) continue;
      const col = (k: string) => h.cols.findIndex((c: string) => c.includes(k));
      const ciFlat = col('flat'), ciBy = col('byelaw');
      const named = ['name1', 'name2', 'name3', 'name4'].map((n) => h.cols.indexOf(n)).filter((x) => x >= 0);
      const nameCols = named.length ? named : h.cols.map((c, i) => (c.includes('name') ? i : -1)).filter((x) => x >= 0);
      const sheetWing = wingNorm(name);
      for (let r = h.idx + 1; r < grid.length; r++) {
        const row = grid[r]; const flat = flatNorm(row[ciFlat]); if (!flat) continue;
        const names = nameCols.map((c) => S(row[c])).filter(Boolean); if (!names.length) continue;
        rows.push({
          wing: sheetWing || '', flatNo: flat, owner: names[0], coOwners: names.slice(1),
          byelaws: ciBy >= 0 && /^y/i.test(S(row[ciBy])),
        });
      }
    }
    // Merge intake contacts onto the flats.
    for (const u of rows) {
      const c = contacts.get(`${u.wing}|${u.flatNo}`);
      if (c) { u.mobile = c.mobile; u.email = c.email; }
    }
    if (rows.length === 0) {
      throw new BadRequestException('No member rows found. Expected per-wing sheets with Flat No. + Name columns.');
    }
    return { rows };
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
    let joint = 0;
    let byelaws = 0;

    for (let i = 0; i < rows.length; i++) {
      const r = rows[i];
      try {
        const co = r.coOwners.length ? r.coOwners.join(' / ') : null;
        await this.prisma.unit.upsert({
          where: { societyId_wing_flatNo: { societyId, wing: r.wing, flatNo: r.flatNo } },
          create: { societyId, wing: r.wing, flatNo: r.flatNo, ownerName: r.owner, coOwners: co, ownerMobile: r.mobile, byelawsSigned: r.byelaws },
          update: { ownerName: r.owner, coOwners: co, ownerMobile: r.mobile, byelawsSigned: r.byelaws },
        });
        flats++;
        if (co) joint++;
        if (r.byelaws) byelaws++;

        const person = await this.prisma.person.create({
          data: { name: r.owner, mobile: r.mobile, email: r.email },
        });

        // A member login is created only where the intake form gave a valid mobile.
        if (r.mobile && /^[0-9]{10}$/.test(r.mobile)) {
          await this.prisma.appUser.upsert({
            where: { phone: r.mobile },
            create: { phone: r.mobile, email: r.email, role: 'OWNER', status: 'INVITED', personId: person.id, societyId },
            update: { personId: person.id, email: r.email, societyId },
          });
          logins++;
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

    return { importId: record.id, totalRows: rows.length, flats, created: logins, jointOwners: joint, byelawsSigned: byelaws, errors: errors.slice(0, 50) };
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
        coOwners: u.coOwners ?? null,
        byelawsSigned: u.byelawsSigned ?? false,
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
