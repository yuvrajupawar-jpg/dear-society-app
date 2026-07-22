import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { join } from 'path';
import { writeFileSync } from 'fs';
import PDFDocument from 'pdfkit';
import * as ExcelJS from 'exceljs';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class RecordsService {
  constructor(private prisma: PrismaService) {}

  /** Allot distinctive share numbers to a member (continues the society's series). */
  async allotShares(membershipId: string, count = 5) {
    const m = await this.prisma.membership.findUnique({
      where: { id: membershipId }, include: { shares: true },
    });
    if (!m) throw new NotFoundException('Membership not found');
    if (m.shares.length) {
      const s = m.shares[0];
      return { distinctiveFrom: s.distinctiveFrom, distinctiveTo: s.distinctiveTo, amountPaid: s.amountPaid, existing: true };
    }
    const n = Math.max(count, 5); // min 5 (Rule 106C-4)
    const agg = await this.prisma.share.aggregate({
      _max: { distinctiveTo: true }, where: { membership: { societyId: m.societyId } },
    });
    const from = (agg._max.distinctiveTo ?? 0) + 1;
    const to = from + n - 1;
    const share = await this.prisma.share.create({
      data: { membershipId, distinctiveFrom: from, distinctiveTo: to, amountPaid: n * 50 },
    });
    return { distinctiveFrom: share.distinctiveFrom, distinctiveTo: share.distinctiveTo, amountPaid: share.amountPaid };
  }

  /** Generate the share certificate (Bye-law 9 & 10). Provisional members excluded (Rule 106C-6). */
  async generateCertificate(membershipId: string) {
    const m = await this.prisma.membership.findUnique({
      where: { id: membershipId },
      include: { person: true, unit: { include: { society: true } }, shares: true, certificate: true },
    });
    if (!m) throw new NotFoundException('Membership not found');
    if (m.type === 'PROVISIONAL' || !m.onCertificate) {
      throw new BadRequestException('Provisional members are not entered on the share certificate (Rule 106C-6)');
    }
    if (!m.shares.length) await this.allotShares(membershipId);
    const shares = m.shares.length ? m.shares : (await this.prisma.membership.findUnique({ where: { id: membershipId }, include: { shares: true } }))!.shares;
    const s = shares[0];

    const certCount = await this.prisma.shareCertificate.count({ where: { membership: { societyId: m.societyId } } });
    const certNo = m.certificate?.certNo ?? `C-${String(certCount + 1).padStart(3, '0')}`;

    const name = `certificate_${membershipId}_${Date.now()}.pdf`;
    const path = join(process.cwd(), 'uploads', name);
    await this.renderCertificate(path, {
      society: m.unit.society?.name ?? '____ Co-operative Housing Society Ltd.',
      certNo,
      member: m.person?.name ?? m.unit.ownerName ?? '',
      flat: `${m.unit.wing ?? ''} / ${m.unit.flatNo}`,
      count: (s.distinctiveTo - s.distinctiveFrom + 1),
      from: s.distinctiveFrom, to: s.distinctiveTo, value: s.amountPaid,
    });
    await this.prisma.shareCertificate.upsert({
      where: { membershipId },
      create: { membershipId, certNo, issuedOn: new Date(), status: 'ISSUED', pdfUri: `/uploads/${name}` },
      update: { pdfUri: `/uploads/${name}`, issuedOn: new Date() },
    });
    return { url: `/uploads/${name}`, certNo };
  }

  /**
   * Generate the statutory registers as a single Excel workbook (Form I, Form J,
   * Share Certificate Register, Nomination). Built from EVERY flat (Unit) — not
   * only formal memberships — so the office can print/complete them before
   * membership is finalised. Excel renders Marathi/Hindi (Devanagari) correctly,
   * unlike PDF, and stays editable.
   */
  async generateRegisters(societyId: string, _type = 'all') {
    const society = await this.prisma.society.findUnique({ where: { id: societyId } });
    if (!society) throw new NotFoundException('Society not found');

    const units = await this.prisma.unit.findMany({
      where: { societyId },
      include: {
        memberships: {
          where: { NOT: { status: 'CEASED' } },
          include: { person: true, shares: true, certificate: true, nominations: true },
        },
      },
    });

    // Order by wing, then numeric flat number.
    const num = (v: any) => { const m = String(v ?? '').match(/\d+/); return m ? parseInt(m[0], 10) : 0; };
    units.sort((a: any, b: any) =>
      String(a.wing ?? '').localeCompare(String(b.wing ?? '')) || num(a.flatNo) - num(b.flatNo));

    const wb = new ExcelJS.Workbook();
    wb.creator = 'Dear Society';
    this.buildFormJ(wb, society.name, units);
    this.buildFormI(wb, society.name, units);
    this.buildCertRegister(wb, society.name, units);
    this.buildNominationRegister(wb, society.name, units);

    const name = `registers_${societyId}_${Date.now()}.xlsx`;
    const path = join(process.cwd(), 'uploads', name);
    await wb.xlsx.writeFile(path);
    return [{ type: 'Statutory registers (Excel)', url: `/uploads/${name}` }];
  }

  // ---------- Excel register builders ----------
  private ownerFull(u: any): string {
    const cur = u.memberships?.find((m: any) => m.status === 'CURRENT') ?? u.memberships?.[0];
    const base = cur?.person?.name ?? u.ownerName ?? '';
    const names = [base, ...(u.coOwners ? String(u.coOwners).split('/').map((s: string) => s.trim()) : [])].filter(Boolean);
    return names.join(' / ');
  }

  private styleHeader(ws: ExcelJS.Worksheet, title: string, rule: string, society: string, headers: string[]) {
    const last = String.fromCharCode(64 + headers.length);
    ws.mergeCells(`A1:${last}1`);
    ws.getCell('A1').value = title;
    ws.getCell('A1').font = { bold: true, size: 14, color: { argb: 'FF1F3864' } };
    ws.getCell('A1').alignment = { horizontal: 'center' };
    ws.mergeCells(`A2:${last}2`);
    ws.getCell('A2').value = `${society}   ·   ${rule}`;
    ws.getCell('A2').font = { size: 10, color: { argb: 'FF666666' } };
    ws.getCell('A2').alignment = { horizontal: 'center' };
    ws.addRow([]);
    const hr = ws.addRow(headers);
    hr.eachCell((c) => {
      c.font = { bold: true, color: { argb: 'FFFFFFFF' } };
      c.fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: 'FFE4930C' } };
      c.alignment = { horizontal: 'center', vertical: 'middle', wrapText: true };
      c.border = { top: { style: 'thin' }, bottom: { style: 'thin' }, left: { style: 'thin' }, right: { style: 'thin' } };
    });
    ws.views = [{ state: 'frozen', ySplit: hr.number }];
  }

  private addBody(ws: ExcelJS.Worksheet, rows: (string | number)[][]) {
    for (const r of rows) {
      const row = ws.addRow(r);
      row.eachCell((c) => {
        c.border = { top: { style: 'hair' }, bottom: { style: 'hair' }, left: { style: 'thin' }, right: { style: 'thin' } };
        c.alignment = { vertical: 'middle', wrapText: true };
      });
    }
  }

  /** Form J — List of Members (Rule 33): Sr · Full Name · Address · Class of Member. */
  private buildFormJ(wb: ExcelJS.Workbook, society: string, units: any[]) {
    const ws = wb.addWorksheet('Form J');
    this.styleHeader(ws, 'List of Members — Form J', 'Rule 33', society,
      ['Sr. No.', 'Full Name of Member', 'Address (Flat)', 'Class of Member']);
    const rows: any[][] = units.map((u, i) => {
      const cur = u.memberships?.find((m: any) => m.status === 'CURRENT');
      return [i + 1, this.ownerFull(u), `${u.wing ?? ''}-${u.flatNo}`, cur ? (cur.type ?? 'Member') : 'Member'];
    });
    this.addBody(ws, rows);
    ws.columns = [{ width: 8 }, { width: 42 }, { width: 16 }, { width: 16 }];
  }

  /** Form I — Register of Members (Rule 32 · s.38). Full statutory columns; share/cert blank until issued. */
  private buildFormI(wb: ExcelJS.Workbook, society: string, units: any[]) {
    const ws = wb.addWorksheet('Form I');
    this.styleHeader(ws, 'Register of Members — Form I', 'Rule 32 · Section 38', society, [
      'Sr. No.', 'Name of Member', 'Address (Flat)', 'Occupation', 'Date of Admission',
      'No. of Shares', 'Distinctive Nos.', 'Amount Paid (₹)', 'Share Cert. No.',
      'Date of Cessation', 'Nominee', 'Remarks',
    ]);
    const rows: any[][] = units.map((u, i) => {
      const cur = u.memberships?.find((m: any) => m.status === 'CURRENT');
      const s = cur?.shares?.[0];
      return [
        i + 1, this.ownerFull(u), `${u.wing ?? ''}-${u.flatNo}`, '',
        cur?.admittedOn ? new Date(cur.admittedOn).toISOString().slice(0, 10) : '',
        s ? (s.distinctiveTo - s.distinctiveFrom + 1) : '',
        s ? `${s.distinctiveFrom}–${s.distinctiveTo}` : '',
        s ? s.amountPaid : '',
        cur?.certificate?.certNo ?? '',
        '', cur?.nominations?.[0]?.nomineeName ?? '',
        u.byelawsSigned ? 'Bye-laws signed' : '',
      ];
    });
    this.addBody(ws, rows);
    ws.columns = [{ width: 7 }, { width: 34 }, { width: 12 }, { width: 14 }, { width: 14 },
      { width: 11 }, { width: 14 }, { width: 13 }, { width: 13 }, { width: 14 }, { width: 22 }, { width: 18 }];
  }

  /** Share Certificate Register: per-wing running certificate number + सही (signature) column to sign on issue. */
  private buildCertRegister(wb: ExcelJS.Workbook, society: string, units: any[]) {
    const ws = wb.addWorksheet('Share Certificate Register');
    this.styleHeader(ws, 'Share Certificate Register', 'Bye-laws 9 & 10', society, [
      'Sr. No.', 'Wing', 'Flat No.', 'Certificate No.', 'Name of Member',
      'No. of Shares', 'Distinctive Nos.', 'Date of Issue', 'सही / Signature',
    ]);
    const perWing = new Map<string, number>();
    const rows: any[][] = units.map((u, i) => {
      const wing = String(u.wing ?? '-');
      const seq = (perWing.get(wing) ?? 0) + 1;
      perWing.set(wing, seq);
      const cur = u.memberships?.find((m: any) => m.status === 'CURRENT');
      const s = cur?.shares?.[0];
      const certNo = cur?.certificate?.certNo ?? `${wing}-${String(seq).padStart(3, '0')}`;
      return [
        i + 1, wing, u.flatNo, certNo, this.ownerFull(u),
        s ? (s.distinctiveTo - s.distinctiveFrom + 1) : '',
        s ? `${s.distinctiveFrom}–${s.distinctiveTo}` : '',
        cur?.certificate?.issuedOn ? new Date(cur.certificate.issuedOn).toISOString().slice(0, 10) : '',
        '',
      ];
    });
    this.addBody(ws, rows);
    ws.columns = [{ width: 7 }, { width: 8 }, { width: 10 }, { width: 14 }, { width: 34 },
      { width: 11 }, { width: 14 }, { width: 13 }, { width: 18 }];
  }

  /** Nomination Register (Rules 106C-8/9). */
  private buildNominationRegister(wb: ExcelJS.Workbook, society: string, units: any[]) {
    const ws = wb.addWorksheet('Nomination Register');
    this.styleHeader(ws, 'Nomination Register', 'Rules 106C-8 / 9', society, [
      'Sr. No.', 'Member', 'Flat', 'Nominee', 'Relationship', 'Share %', 'Recorded On',
    ]);
    const rows: any[][] = [];
    let sr = 1;
    for (const u of units) {
      const cur = u.memberships?.find((m: any) => m.status === 'CURRENT');
      const noms = cur?.nominations ?? [];
      if (!noms.length) {
        rows.push([sr++, this.ownerFull(u), `${u.wing ?? ''}-${u.flatNo}`, '', '', '', '']);
      } else {
        for (const n of noms) {
          rows.push([sr++, this.ownerFull(u), `${u.wing ?? ''}-${u.flatNo}`,
            n.nomineeName ?? '', n.relationship ?? '', n.proportion ?? '',
            n.recordedOn ? new Date(n.recordedOn).toISOString().slice(0, 10) : '']);
        }
      }
    }
    this.addBody(ws, rows);
    ws.columns = [{ width: 7 }, { width: 34 }, { width: 12 }, { width: 28 }, { width: 16 }, { width: 9 }, { width: 14 }];
  }

  // ---------- PDF renderers ----------
  private renderCertificate(path: string, d: any): Promise<void> {
    return new Promise((resolve) => {
      const doc = new PDFDocument({ size: 'A4', margin: 54 });
      const chunks: Buffer[] = [];
      doc.on('data', (c: Buffer) => chunks.push(c));
      doc.on('end', () => { writeFileSync(path, Buffer.concat(chunks)); resolve(); });

      doc.rect(30, 30, doc.page.width - 60, doc.page.height - 60).lineWidth(2).stroke('#1F3864');
      doc.moveDown(1);
      doc.fontSize(18).font('Helvetica-Bold').fillColor('#1F3864').text(d.society, { align: 'center' });
      doc.moveDown(0.2).fontSize(13).fillColor('#000').text('SHARE CERTIFICATE', { align: 'center' });
      doc.moveDown(0.2).fontSize(10).fillColor('#666').text('(Bye-laws 9 & 10)', { align: 'center' });
      doc.moveDown(1.5).fillColor('#000').fontSize(11);
      doc.text(`Certificate No.: ${d.certNo}`);
      doc.text(`This is to certify that ${d.member}, holder of Flat No. ${d.flat},`);
      doc.text(`is the registered holder of ${d.count} fully paid shares of Rs. 50 each`);
      doc.text(`(distinctive numbers ${d.from} to ${d.to}), value Rs. ${d.value}.`);
      doc.moveDown(0.6).text(`Date of issue: ____ / ____ / 2026`);
      doc.moveDown(3);
      doc.fontSize(10).text('Chairman', 70, doc.y, { continued: false });
      const y = doc.y - 12;
      doc.text('Secretary', 250, y);
      doc.text('Member', 430, y);
      doc.moveDown(2).fontSize(9).fillColor('#666').text('Affix the society seal here.', { align: 'center' });
      doc.end();
    });
  }

  private renderRegister(title: string, rule: string, society: string, ms: any[], kind: 'I' | 'J' | 'N'): Promise<string> {
    const name = `register_${kind}_${Date.now()}.pdf`;
    const path = join(process.cwd(), 'uploads', name);
    return new Promise((resolve) => {
      const doc = new PDFDocument({ size: 'A4', margin: 40, layout: 'landscape' });
      const chunks: Buffer[] = [];
      doc.on('data', (c: Buffer) => chunks.push(c));
      doc.on('end', () => { writeFileSync(path, Buffer.concat(chunks)); resolve(`/uploads/${name}`); });

      doc.fontSize(13).font('Helvetica-Bold').fillColor('#1F3864').text(title, { align: 'center' });
      doc.fontSize(9).font('Helvetica').fillColor('#666').text(`${society}  ·  ${rule}`, { align: 'center' });
      doc.moveDown(0.8).fillColor('#000').fontSize(9);

      const line = (cols: string[]) => doc.font('Helvetica').text(cols.join('   |   '));
      if (kind === 'I') {
        doc.font('Helvetica-Bold').text('No. | Member | Flat | Shares | Distinctive | Paid(Rs) | Admitted | Nominee');
        ms.forEach((m) => {
          const s = m.shares[0];
          line([
            m.memberNo ?? '-', m.person?.name ?? m.unit.ownerName ?? '-',
            `${m.unit.wing ?? ''}/${m.unit.flatNo}`,
            s ? String(s.distinctiveTo - s.distinctiveFrom + 1) : '-',
            s ? `${s.distinctiveFrom}-${s.distinctiveTo}` : '-',
            s ? String(s.amountPaid) : '-',
            m.admittedOn ? new Date(m.admittedOn).toISOString().slice(0, 10) : '-',
            m.nominations[0]?.nomineeName ?? '-',
          ]);
        });
      } else if (kind === 'J') {
        doc.font('Helvetica-Bold').text('Sr | Member | Flat | Shares | Date of membership');
        ms.forEach((m, i) => {
          const s = m.shares[0];
          line([
            String(i + 1), m.person?.name ?? m.unit.ownerName ?? '-',
            `${m.unit.wing ?? ''}/${m.unit.flatNo}`,
            s ? String(s.distinctiveTo - s.distinctiveFrom + 1) : '-',
            m.admittedOn ? new Date(m.admittedOn).toISOString().slice(0, 10) : '-',
          ]);
        });
      } else {
        doc.font('Helvetica-Bold').text('Member | Flat | Nominee | Relationship | Share% | Recorded');
        ms.forEach((m) => {
          (m.nominations.length ? m.nominations : [null]).forEach((n: any) => {
            line([
              m.person?.name ?? '-', `${m.unit.wing ?? ''}/${m.unit.flatNo}`,
              n?.nomineeName ?? '-', n?.relationship ?? '-',
              n ? String(n.proportion) : '-',
              n?.recordedOn ? new Date(n.recordedOn).toISOString().slice(0, 10) : '-',
            ]);
          });
        });
      }
      doc.moveDown(1).fontSize(8).fillColor('#666')
        .text('System-generated worksheet. Print, bind, page-number and authenticate with the society seal & signatures.');
      doc.end();
    });
  }
}
