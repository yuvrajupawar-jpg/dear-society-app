import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { join } from 'path';
import { writeFileSync } from 'fs';
import PDFDocument from 'pdfkit';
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

  /** Generate the statutory registers (Form I / Form J / Nomination). type=all|formI|formJ|nomination */
  async generateRegisters(societyId: string, type = 'all') {
    const society = await this.prisma.society.findUnique({ where: { id: societyId } });
    if (!society) throw new NotFoundException('Society not found');
    const ms = await this.prisma.membership.findMany({
      where: { societyId, status: 'CURRENT' },
      include: { person: true, unit: true, shares: true, nominations: true },
      orderBy: { memberNo: 'asc' },
    });

    const want = (t: string) => type === 'all' || type === t;
    const out: { type: string; url: string }[] = [];
    if (want('formI')) out.push({ type: 'Form I', url: await this.renderRegister('Register of Members — Form I', 'Rule 32 · s.38', society.name, ms, 'I') });
    if (want('formJ')) out.push({ type: 'Form J', url: await this.renderRegister('List of Members — Form J', 'Rule 33', society.name, ms, 'J') });
    if (want('nomination')) out.push({ type: 'Nomination', url: await this.renderRegister('Nomination Register', 'Rules 106C-8/9', society.name, ms, 'N') });
    return out;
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
