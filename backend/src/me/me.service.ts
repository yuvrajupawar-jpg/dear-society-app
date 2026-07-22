import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { join } from 'path';
import { writeFileSync } from 'fs';
import PDFDocument from 'pdfkit';
import { PrismaService } from '../prisma/prisma.service';
import { JwtUser } from '../auth/jwt.guard';
import { OcrService } from '../ocr/ocr.service';

@Injectable()
export class MeService {
  constructor(
    private prisma: PrismaService,
    private ocrService: OcrService,
  ) {}

  private async primaryUnit(user: JwtUser) {
    const appUser = await this.prisma.appUser.findUnique({
      where: { id: user.sub },
      include: { person: true },
    });
    if (!appUser) throw new NotFoundException('User not found');
    const unit = await this.prisma.unit.findFirst({
      where: { ownerMobile: appUser.phone },
      include: { society: true, memberships: { where: { status: 'CURRENT' }, include: { person: true } } },
    });
    return { appUser, unit };
  }

  /** Owner context + identity-match result (S03). */
  async me(user: JwtUser) {
    const { appUser, unit } = await this.primaryUnit(user);
    let identityMatch: 'SAME' | 'DIFFERENT' | null = null;
    if (unit) {
      identityMatch =
        unit.registrationSignatory && unit.registrationSignatory !== unit.ownerName
          ? 'DIFFERENT'
          : 'SAME';
    }
    return {
      person: appUser.person,
      role: appUser.role,
      unit: unit
        ? { id: unit.id, wing: unit.wing, flatNo: unit.flatNo, area: unit.area, society: unit.society?.name }
        : null,
      identityMatch,
      declaredReason: unit?.declaredReason ?? null,
      hasMembership: !!unit?.memberships?.length,
    };
  }

  /** Owner self-declares how they acquired the flat (drives the document list + case). */
  async declare(user: JwtUser, reason: string) {
    const { unit } = await this.primaryUnit(user);
    if (!unit) throw new BadRequestException('No flat linked to your login');
    const allowed = ['ORIGINAL', 'TRANSFER', 'GIFT', 'RELEASE', 'DEATH', 'ASSOCIATE'];
    if (!allowed.includes(reason)) throw new BadRequestException('Invalid reason');
    await this.prisma.unit.update({ where: { id: unit.id }, data: { declaredReason: reason } });
    return { declaredReason: reason };
  }

  /** Upload a document against the owner's flat (S04). */
  async uploadDocument(user: JwtUser, file: Express.Multer.File, docType: string) {
    if (!file?.buffer) throw new BadRequestException('No file uploaded');
    const { unit } = await this.primaryUnit(user);
    if (!unit) throw new BadRequestException('No flat linked to your login');
    const name = `${unit.id}_${docType}_${Date.now()}_${file.originalname}`.replace(/\s+/g, '_');
    writeFileSync(join(process.cwd(), 'uploads', name), file.buffer);
    const doc = await this.prisma.document.create({
      data: { unitId: unit.id, docType: docType as any, uri: `/uploads/${name}` },
    });
    return { id: doc.id, docType: doc.docType, url: doc.uri };
  }

  /** Run OCR (tesseract.js) on an uploaded document and store the extracted fields. */
  async ocr(docId: string) {
    const doc = await this.prisma.document.findUnique({ where: { id: docId } });
    if (!doc) throw new NotFoundException('Document not found');
    const abs = join(process.cwd(), doc.uri.replace(/^\/+/, '')); // '/uploads/x' -> cwd/uploads/x
    const result = await this.ocrService.extractFromFile(abs);
    await this.prisma.document.update({ where: { id: docId }, data: { ocrJson: result.fields as any } });
    return { docId, ...result };
  }

  /** Generate the membership application PDF (Rule 106C-4) (S05). */
  async generateApplication(
    user: JwtUser,
    body: { occupation?: string; address?: string; shares?: number },
  ) {
    const { appUser, unit } = await this.primaryUnit(user);
    if (!unit) throw new BadRequestException('No flat linked to your login');
    const p = appUser.person;
    const shares = Math.max(body.shares ?? 5, 5); // min 5 (Rule 106C-4)

    const name = `application_${unit.id}_${Date.now()}.pdf`;
    const path = join(process.cwd(), 'uploads', name);
    await this.renderApplicationPdf(path, {
      society: unit.society?.name ?? '____ Co-operative Housing Society Ltd.',
      flat: `${unit.wing ?? ''} / ${unit.flatNo}`,
      name: p?.name ?? unit.ownerName ?? '',
      address: body.address ?? p?.address ?? '',
      occupation: body.occupation ?? p?.occupation ?? '',
      shares,
      value: shares * 50,
    });

    await this.prisma.document.create({
      data: { unitId: unit.id, docType: 'APPLICATION', uri: `/uploads/${name}` },
    });
    return { url: `/uploads/${name}` };
  }

  private renderApplicationPdf(path: string, d: any): Promise<void> {
    return new Promise((resolve) => {
      const doc = new PDFDocument({ size: 'A4', margin: 54 });
      const chunks: Buffer[] = [];
      doc.on('data', (c: Buffer) => chunks.push(c));
      doc.on('end', () => {
        writeFileSync(path, Buffer.concat(chunks));
        resolve();
      });

      doc.fontSize(15).font('Helvetica-Bold').text('APPLICATION FOR MEMBERSHIP', { align: 'center' });
      doc.moveDown(0.3);
      doc.fontSize(9).font('Helvetica').fillColor('#666')
        .text(`${d.society}  ·  Form per Bye-laws (Rule 106C-4)`, { align: 'center' });
      doc.moveDown(1.2).fillColor('#000');

      doc.fontSize(11).text('To,\nThe Secretary,');
      doc.moveDown(0.6);
      doc.text(
        `I, ${d.name}, owner/occupant of Flat No. ${d.flat}, hereby apply for membership of the ` +
        `${d.society} and for ${d.shares} shares of Rs. 50 each (total Rs. ${d.value}). ` +
        `I enclose the entrance fee of Rs. 500 and the certified copy of my registered agreement / ` +
        `gift deed as required under Rule 106C-4.`,
        { align: 'justify' },
      );
      doc.moveDown(0.8);
      doc.text(`Address: ${d.address || '____________________'}`);
      doc.text(`Occupation: ${d.occupation || '____________'}`);
      doc.moveDown(0.8);
      doc.text('I have understood and undertake to abide by the Act, Rules and the bye-laws of the Society.',
        { align: 'justify' });
      doc.moveDown(2);
      doc.text('Date: ____ / ____ / 2026', { continued: true }).text('        Signature: ____________________', { align: 'right' });
      doc.moveDown(2);
      doc.fontSize(9).fillColor('#666').text('Admission subject to approval by the Managing Committee.', { align: 'center' });
      doc.end();
    });
  }

  /** Ensure the owner has a membership (draft) to attach a nomination to. */
  private async ensureMembership(user: JwtUser) {
    const { appUser, unit } = await this.primaryUnit(user);
    if (!unit) throw new BadRequestException('No flat linked to your login');
    if (!appUser.personId) throw new BadRequestException('No person profile linked');
    let m = await this.prisma.membership.findFirst({
      where: { unitId: unit.id, personId: appUser.personId, NOT: { status: 'CEASED' } },
    });
    if (!m) {
      m = await this.prisma.membership.create({
        data: { societyId: unit.societyId, unitId: unit.id, personId: appUser.personId, status: 'DRAFT' },
      });
    }
    return { m, appUser, unit };
  }

  /** Save a nominee (S06). Bye-laws 31–35 / Rule 106C-8. */
  async addNomination(user: JwtUser, dto: { nomineeName: string; relationship?: string; proportion?: number }) {
    const { m } = await this.ensureMembership(user);
    return this.prisma.nomination.create({
      data: {
        membershipId: m.id, nomineeName: dto.nomineeName,
        relationship: dto.relationship, proportion: dto.proportion ?? 100, recordedOn: new Date(),
      },
    });
  }

  /** Generate the nomination form PDF (S07). Bye-law 32. */
  async generateNomination(user: JwtUser) {
    const { m } = await this.ensureMembership(user);
    const full = await this.prisma.membership.findUnique({
      where: { id: m.id },
      include: { nominations: { where: { revoked: false } }, person: true, unit: { include: { society: true } } },
    });
    if (!full || !full.nominations.length) throw new BadRequestException('Add a nominee first');

    const name = `nomination_${full.unitId}_${Date.now()}.pdf`;
    const path = join(process.cwd(), 'uploads', name);
    await new Promise<void>((resolve) => {
      const doc = new PDFDocument({ size: 'A4', margin: 54 });
      const chunks: Buffer[] = [];
      doc.on('data', (c: Buffer) => chunks.push(c));
      doc.on('end', () => { writeFileSync(path, Buffer.concat(chunks)); resolve(); });
      doc.fontSize(14).font('Helvetica-Bold').text('FORM OF NOMINATION', { align: 'center' });
      doc.moveDown(0.3).fontSize(9).font('Helvetica').fillColor('#666')
        .text(`${full.unit.society?.name}  ·  Bye-law 32 · Rule 106C-8`, { align: 'center' });
      doc.moveDown(1.2).fillColor('#000').fontSize(11);
      doc.text(`I, ${full.person?.name ?? full.unit.ownerName}, member holding Flat ${full.unit.wing ?? ''}/${full.unit.flatNo}, hereby nominate the following person(s) to whom my shares and interest in the society shall be transferred on my death:`, { align: 'justify' });
      doc.moveDown(0.8);
      full.nominations.forEach((n: any) => doc.text(`•  ${n.nomineeName} (${n.relationship ?? '—'})   —   ${n.proportion}%`));
      doc.moveDown(2);
      doc.text('Date: ____ / ____ / 2026', { continued: true }).text('   Member signature: __________   Witness: __________', { align: 'right' });
      doc.end();
    });
    return { url: `/uploads/${name}` };
  }
}
