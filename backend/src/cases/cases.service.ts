import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { join } from 'path';
import { writeFileSync } from 'fs';
import PDFDocument from 'pdfkit';
import { PrismaService } from '../prisma/prisma.service';
import { NotificationsService } from '../notifications/notifications.service';

@Injectable()
export class CasesService {
  constructor(
    private prisma: PrismaService,
    private notify: NotificationsService,
  ) {}

  /**
   * Classify a flat into a case type and create/refresh a DRAFT membership + Case.
   * Rules mirror the Case-Handling diagram:
   *   same signatory        -> PRE_REGISTRATION
   *   different + death cert -> DEATH_NOMINATION
   *   different + release    -> RELEASE
   *   different (default)    -> TRANSFER
   */
  async classify(unitId: string) {
    const unit = await this.prisma.unit.findUnique({
      where: { id: unitId },
      include: { documents: true, memberships: { where: { NOT: { status: 'CEASED' } } } },
    });
    if (!unit) throw new NotFoundException('Unit not found');

    // owner person: from the owner's login, else create from the roster name
    const owner = unit.ownerMobile
      ? await this.prisma.appUser.findUnique({ where: { phone: unit.ownerMobile } })
      : null;
    let personId = owner?.personId ?? null;
    if (!personId) {
      const p = await this.prisma.person.create({ data: { name: unit.ownerName ?? unit.flatNo } });
      personId = p.id;
    }

    const identityDifferent = !!unit.registrationSignatory && unit.registrationSignatory !== unit.ownerName;
    const hasDeath = unit.documents.some((d: any) => d.docType === 'DEATH_CERT');
    const hasRelease = unit.documents.some((d: any) => d.docType === 'RELEASE_DEED');

    // Owner's self-declaration takes priority; else infer from identity + documents.
    let caseType: any = 'PRE_REGISTRATION';
    const declared = (unit as any).declaredReason as string | null;
    if (declared) {
      caseType = ({
        ORIGINAL: 'PRE_REGISTRATION', TRANSFER: 'TRANSFER', GIFT: 'TRANSFER',
        RELEASE: 'RELEASE', DEATH: 'DEATH_NOMINATION', ASSOCIATE: 'ASSOCIATE',
      } as Record<string, string>)[declared] ?? 'TRANSFER';
    } else if (identityDifferent) {
      if (hasDeath) caseType = 'DEATH_NOMINATION';
      else if (hasRelease) caseType = 'RELEASE';
      else caseType = 'TRANSFER';
    }

    // draft membership (one per unit+person)
    let membership = unit.memberships.find((m: any) => m.personId === personId);
    if (!membership) {
      membership = await this.prisma.membership.create({
        data: { societyId: unit.societyId, unitId: unit.id, personId, status: 'DRAFT' },
      });
    }

    const kase = await this.prisma.case.create({
      data: { membershipId: membership.id, caseType, state: 'NEW' },
    });
    return { unitId, membershipId: membership.id, caseId: kase.id, caseType };
  }

  /** Approve a case -> make the membership CURRENT with the correct type/origin. */
  async approve(caseId: string) {
    const kase = await this.prisma.case.findUnique({
      where: { id: caseId }, include: { membership: true },
    });
    if (!kase) throw new NotFoundException('Case not found');
    const m = kase.membership;

    const isDeath = kase.caseType === 'DEATH_NOMINATION' || kase.caseType === 'DEATH_HEIRSHIP';
    const origin =
      kase.caseType === 'PRE_REGISTRATION' ? 'PRE'
      : kase.caseType === 'TRANSFER' ? 'TRANSFER'
      : kase.caseType === 'RELEASE' ? 'RELEASE'
      : isDeath ? 'DEATH' : 'POST';
    const type = isDeath ? 'PROVISIONAL' : m.type; // provisional member on death (Rule 106C-6)

    const count = await this.prisma.membership.count({
      where: { societyId: m.societyId, memberNo: { not: null } },
    });
    const memberNo = m.memberNo ?? `M-${String(count + 1).padStart(3, '0')}`;

    await this.prisma.membership.update({
      where: { id: m.id },
      data: {
        status: 'CURRENT', origin: origin as any, type: type as any, memberNo,
        onCertificate: type !== 'PROVISIONAL', admittedOn: new Date(),
      },
    });
    await this.prisma.case.update({ where: { id: caseId }, data: { state: 'APPROVED' } });

    // Notify the member (SMS/WhatsApp) that they're approved.
    const person = await this.prisma.person.findUnique({ where: { id: m.personId } });
    await this.notify.sendApproved({ phone: person?.mobile }, memberNo);

    return { caseId, membershipId: m.id, memberNo, type, origin };
  }

  /** Flag a case for the advocate (e.g. death with unclear heirship). */
  async refer(caseId: string, note?: string) {
    return this.prisma.case.update({
      where: { id: caseId }, data: { state: 'ADVOCATE_REFERRAL', note },
    });
  }

  /** Generate the case-specific statutory form (Y-4 / Y-5 / Y-5A). */
  async generateForm(caseId: string, type: 'Y4' | 'Y5' | 'Y5A') {
    const kase = await this.prisma.case.findUnique({
      where: { id: caseId },
      include: { membership: { include: { person: true, unit: { include: { society: true } } } } },
    });
    if (!kase) throw new NotFoundException('Case not found');
    const m = kase.membership;
    const name = `${type}_${m.unitId}_${Date.now()}.pdf`;
    const path = join(process.cwd(), 'uploads', name);

    const meta: Record<string, { title: string; rule: string; body: string }> = {
      Y4: {
        title: 'FORM Y-4 — APPLICATION FOR PROVISIONAL MEMBERSHIP',
        rule: 'Rule 106C-6(1)',
        body: `I, the nominee / legal representative of the deceased member, apply for provisional membership of ${m.unit.society?.name}. I enclose the death certificate, the deceased member’s share certificate and an indemnity bond, and request provisional membership until the legal heirs are brought on record.`,
      },
      Y5: {
        title: 'FORM Y-5 — APPLICATION FOR MEMBERSHIP BY LEGAL HEIRS',
        rule: 'Rule 106C-6(2)',
        body: `I, the legal heir of the deceased member, apply for membership of ${m.unit.society?.name} on the basis of a duly registered Family Arrangement, enclosed with an indemnity bond. I request that the shares and interest in Flat ${m.unit.wing ?? ''}/${m.unit.flatNo} be transferred to me.`,
      },
      Y5A: {
        title: 'FORM Y-5A — APPLICATION FOR ASSOCIATE MEMBERSHIP',
        rule: 'Rule 106C-5',
        body: `I, being related to the member, apply for Associate Membership with the member’s written recommendation and the entrance fee. My name will not appear on the share certificate; I may participate and vote with the member’s prior written consent.`,
      },
    };
    const f = meta[type];
    await this.renderForm(path, {
      title: f.title, rule: f.rule, body: f.body,
      society: m.unit.society?.name ?? '____ Co-operative Housing Society Ltd.',
      member: m.person?.name ?? m.unit.ownerName ?? '',
      flat: `${m.unit.wing ?? ''} / ${m.unit.flatNo}`,
    });
    await this.prisma.document.create({
      data: { unitId: m.unitId, docType: 'OTHER', uri: `/uploads/${name}` },
    });
    return { url: `/uploads/${name}`, type };
  }

  private renderForm(path: string, d: any): Promise<void> {
    return new Promise((resolve) => {
      const doc = new PDFDocument({ size: 'A4', margin: 54 });
      const chunks: Buffer[] = [];
      doc.on('data', (c: Buffer) => chunks.push(c));
      doc.on('end', () => { writeFileSync(path, Buffer.concat(chunks)); resolve(); });

      doc.fontSize(14).font('Helvetica-Bold').text(d.title, { align: 'center' });
      doc.moveDown(0.3).fontSize(9).font('Helvetica').fillColor('#666')
        .text(`${d.society}  ·  ${d.rule}`, { align: 'center' });
      doc.moveDown(1.2).fillColor('#000').fontSize(11);
      doc.text('To,\nThe Secretary,');
      doc.moveDown(0.6);
      doc.text(`Re: Flat No. ${d.flat}  ·  ${d.member}`);
      doc.moveDown(0.6);
      doc.text(d.body, { align: 'justify' });
      doc.moveDown(2);
      doc.text('Date: ____ / ____ / 2026', { continued: true }).text('        Signature: ____________________', { align: 'right' });
      doc.end();
    });
  }
}
