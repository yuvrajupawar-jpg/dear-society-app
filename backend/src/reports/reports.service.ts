import { Injectable } from '@nestjs/common';
import { join } from 'path';
import * as XLSX from 'xlsx';
import { PrismaService } from '../prisma/prisma.service';

export interface ReportFilters {
  status?: string;        // MEMBER | PENDING | NON_MEMBER
  memberType?: string;    // MEMBER | ASSOCIATE | JOINT | PROVISIONAL | NOMINAL
  caseType?: string;
  wing?: string;
  search?: string;        // name / flat / mobile
  hasCertificate?: boolean;
  hasNomination?: boolean;
  docsPending?: boolean;  // no documents uploaded
  activation?: string;    // INVITED | ACTIVE | DISABLED | NO_LOGIN
}

@Injectable()
export class ReportsService {
  constructor(private prisma: PrismaService) {}

  /** Enriched one-row-per-flat dataset that every report/filter runs on. */
  private async rows(societyId: string) {
    const units = await this.prisma.unit.findMany({
      where: { societyId },
      include: {
        documents: true,
        memberships: {
          where: { NOT: { status: 'CEASED' } },
          include: {
            person: true, shares: true, certificate: true,
            nominations: { where: { revoked: false } },
            cases: { orderBy: { updatedAt: 'desc' }, take: 1 },
          },
        },
      },
      orderBy: [{ wing: 'asc' }, { flatNo: 'asc' }],
    });
    const phones = units.map((u: any) => u.ownerMobile).filter(Boolean) as string[];
    const owners = await this.prisma.appUser.findMany({ where: { phone: { in: phones } } });
    const byPhone = new Map(owners.map((o: any) => [o.phone, o]));

    return units.map((u: any) => {
      const cur = u.memberships.find((m: any) => m.status === 'CURRENT');
      const draft = u.memberships.find((m: any) => m.status === 'DRAFT');
      const m = cur ?? draft;
      const kase = m?.cases?.[0];
      const user: any = u.ownerMobile ? byPhone.get(u.ownerMobile) : undefined;
      return {
        wing: u.wing ?? '',
        flatNo: u.flatNo,
        owner: m?.person?.name ?? u.ownerName ?? '',
        mobile: u.ownerMobile ?? '',
        status: cur ? 'MEMBER' : draft ? 'PENDING' : 'NON_MEMBER',
        memberType: cur?.type ?? '',
        memberNo: cur?.memberNo ?? '',
        caseType: kase?.caseType ?? '',
        caseState: kase?.state ?? '',
        hasCertificate: !!cur?.certificate,
        hasNomination: (m?.nominations?.length ?? 0) > 0,
        docsCount: u.documents.length,
        activation: user ? user.status : 'NO_LOGIN',
      };
    });
  }

  async query(societyId: string, f: ReportFilters = {}) {
    let rows = await this.rows(societyId);
    if (f.status) rows = rows.filter((r: any) => r.status === f.status);
    if (f.memberType) rows = rows.filter((r: any) => r.memberType === f.memberType);
    if (f.caseType) rows = rows.filter((r: any) => r.caseType === f.caseType);
    if (f.wing) rows = rows.filter((r: any) => r.wing === f.wing);
    if (f.hasCertificate !== undefined) rows = rows.filter((r: any) => r.hasCertificate === f.hasCertificate);
    if (f.hasNomination !== undefined) rows = rows.filter((r: any) => r.hasNomination === f.hasNomination);
    if (f.docsPending) rows = rows.filter((r: any) => r.docsCount === 0);
    if (f.activation) rows = rows.filter((r: any) => r.activation === f.activation);
    if (f.search) {
      const q = f.search.toLowerCase();
      rows = rows.filter((r: any) =>
        r.owner.toLowerCase().includes(q) || r.flatNo.toLowerCase().includes(q) || r.mobile.includes(q));
    }
    const summary = {
      total: rows.length,
      members: rows.filter((r: any) => r.status === 'MEMBER').length,
      pending: rows.filter((r: any) => r.status === 'PENDING').length,
      nonMembers: rows.filter((r: any) => r.status === 'NON_MEMBER').length,
    };
    return { summary, rows };
  }

  /** Export the (filtered) report to a real .xlsx via SheetJS. */
  async export(societyId: string, f: ReportFilters = {}) {
    const { rows } = await this.query(societyId, f);
    const header = ['Wing', 'Flat', 'Owner', 'Mobile', 'Status', 'Type', 'Member No',
      'Case', 'Certificate', 'Nomination', 'Docs', 'Activation'];
    const aoa = [header, ...rows.map((r: any) => [
      r.wing, r.flatNo, r.owner, r.mobile, r.status, r.memberType, r.memberNo,
      r.caseType, r.hasCertificate ? 'Yes' : 'No', r.hasNomination ? 'Yes' : 'No', r.docsCount, r.activation,
    ])];
    const ws = XLSX.utils.aoa_to_sheet(aoa);
    const wb = XLSX.utils.book_new();
    XLSX.utils.book_append_sheet(wb, ws, 'Report');
    const name = `report_${societyId}_${Date.now()}.xlsx`;
    XLSX.writeFile(wb, join(process.cwd(), 'uploads', name));
    return { url: `/uploads/${name}`, count: rows.length };
  }

  /** Named report presets shown in the app. */
  catalog() {
    return [
      { id: 'member-vs-non', label: 'Member vs Non-member', filters: {} },
      { id: 'pending-docs', label: 'Pending documents', filters: { docsPending: true } },
      { id: 'transfer', label: 'Transfer cases', filters: { caseType: 'TRANSFER' } },
      { id: 'death', label: 'Death / advocate referral', filters: { caseType: 'DEATH_NOMINATION' } },
      { id: 'certificates', label: 'Certificate issued', filters: { hasCertificate: true } },
      { id: 'no-nomination', label: 'Nomination missing', filters: { hasNomination: false } },
      { id: 'not-activated', label: 'Not activated', filters: { activation: 'INVITED' } },
    ];
  }
}
