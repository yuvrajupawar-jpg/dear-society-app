import { BadRequestException, Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

/**
 * Discrepancy & seminar workflow.
 *
 * Three sources of truth for each flat:
 *   • COMMITTEE — the list the committee uploaded (stored on Unit).
 *   • OFFICE    — the authoritative record our office builds from documents (OfficeRecord).
 *   • OWNER     — what the owner declares at the seminar (SeminarSubmission).
 *
 * `compare()` diffs COMMITTEE vs OFFICE and raises Discrepancy rows. The advocate
 * approves/rejects owner submissions; a rejection surfaces to the member in their
 * mobile login (visibleToMember).
 */
@Injectable()
export class DiscrepanciesService {
  constructor(private prisma: PrismaService) {}

  // Loosely-typed handle so new Prisma models compile before the client is
  // regenerated in CI (Render runs `prisma generate` on deploy).
  private get db(): any {
    return this.prisma as any;
  }

  private norm(v?: string | null): string {
    return (v ?? '')
      .toString()
      .replace(/\s+/g, ' ')
      .replace(/[.,]/g, '')
      .trim()
      .toLowerCase();
  }

  // ---------- Office authoritative record ----------
  async setOfficeRecord(societyId: string, unitId: string, data: any, preparedBy?: string) {
    const unit = await this.prisma.unit.findFirst({ where: { id: unitId, societyId } });
    if (!unit) throw new BadRequestException('Unknown unit for this society');
    return this.db.officeRecord.upsert({
      where: { unitId },
      create: {
        societyId, unitId,
        ownerName: data.ownerName ?? null,
        coOwners: data.coOwners ?? null,
        address: data.address ?? null,
        acquisitionMode: data.acquisitionMode ?? null,
        mobile: data.mobile ?? null,
        email: data.email ?? null,
        documentRefs: data.documentRefs ?? undefined,
        preparedBy,
        verified: !!data.verified,
        note: data.note ?? null,
      },
      update: {
        ownerName: data.ownerName ?? null,
        coOwners: data.coOwners ?? null,
        address: data.address ?? null,
        acquisitionMode: data.acquisitionMode ?? null,
        mobile: data.mobile ?? null,
        email: data.email ?? null,
        documentRefs: data.documentRefs ?? undefined,
        verified: data.verified ?? undefined,
        note: data.note ?? null,
      },
    });
  }

  // ---------- Comparison engine ----------
  /**
   * Diff the committee list (Unit) against the office record (OfficeRecord) and
   * upsert Discrepancy rows. Human decisions (RESOLVED/DISMISSED) are preserved;
   * fields that now match have their OPEN discrepancy cleared.
   */
  async compare(societyId: string) {
    const units = await this.db.unit.findMany({
      where: { societyId },
      include: { officeRecord: true, discrepancies: true },
    });

    let raised = 0;
    let cleared = 0;
    let comparedUnits = 0;

    for (const u of units) {
      const off = u.officeRecord;
      if (!off) continue; // no authoritative record yet → nothing to compare
      comparedUnits++;

      const checks: { field: string; committee?: string | null; office?: string | null }[] = [
        { field: 'OWNER_NAME', committee: u.ownerName, office: off.ownerName },
        { field: 'CO_OWNERS', committee: u.coOwners, office: off.coOwners },
        { field: 'ACQUISITION', committee: u.declaredReason, office: off.acquisitionMode },
        { field: 'CONTACT', committee: u.ownerMobile, office: off.mobile },
      ];

      // MISSING_OWNER: committee had no name but office does.
      if (!this.norm(u.ownerName) && this.norm(off.ownerName)) {
        checks.push({ field: 'MISSING_OWNER', committee: u.ownerName, office: off.ownerName });
      }

      for (const c of checks) {
        // Only compare when the office side actually has a value.
        const officeHas = this.norm(c.office).length > 0;
        const mismatch = officeHas && this.norm(c.committee) !== this.norm(c.office);
        const existing = (u.discrepancies || []).find((d: any) => d.field === c.field);

        if (mismatch) {
          if (existing && (existing.status === 'RESOLVED' || existing.status === 'DISMISSED')) {
            continue; // respect human decision
          }
          await this.db.discrepancy.upsert({
            where: { unitId_field: { unitId: u.id, field: c.field } },
            create: {
              societyId, unitId: u.id, field: c.field,
              committeeValue: c.committee ?? null, officeValue: c.office ?? null,
              status: 'FLAGGED_TO_COMMITTEE',
            },
            update: {
              committeeValue: c.committee ?? null, officeValue: c.office ?? null,
            },
          });
          raised++;
        } else if (existing && existing.status !== 'DISMISSED') {
          // Values now agree → clear an auto-raised discrepancy.
          await this.db.discrepancy.update({
            where: { id: existing.id },
            data: { status: 'RESOLVED', resolvedAt: new Date() },
          });
          cleared++;
        }
      }
    }

    return { societyId, units: units.length, comparedUnits, raised, cleared };
  }

  list(societyId: string, status?: string) {
    return this.db.discrepancy.findMany({
      where: { societyId, ...(status ? { status } : {}) },
      include: { unit: { select: { wing: true, flatNo: true, ownerName: true } } },
      orderBy: [{ status: 'asc' }, { createdAt: 'desc' }],
    });
  }

  async updateDiscrepancy(id: string, data: { status?: string; visibleToMember?: boolean; note?: string }) {
    return this.db.discrepancy.update({
      where: { id },
      data: {
        status: data.status ?? undefined,
        visibleToMember: data.visibleToMember ?? undefined,
        note: data.note ?? undefined,
        resolvedAt: data.status === 'RESOLVED' ? new Date() : undefined,
      },
    });
  }

  // ---------- Seminar submissions ----------
  async submit(societyId: string | undefined, unitId: string, submittedByUserId: string | undefined, data: any) {
    // societyId is optional — an owner submitting from their mobile only knows
    // their unit; derive the tenant from the unit itself.
    const unit = await this.prisma.unit.findFirst({
      where: { id: unitId, ...(societyId ? { societyId } : {}) },
    });
    if (!unit) throw new BadRequestException('Unknown unit');
    if (!data.declaredOwner || !`${data.declaredOwner}`.trim()) {
      throw new BadRequestException('declaredOwner is required');
    }
    return this.db.seminarSubmission.create({
      data: {
        societyId: unit.societyId, unitId, submittedByUserId,
        declaredOwner: `${data.declaredOwner}`.trim(),
        declaredCoOwners: data.declaredCoOwners ?? null,
        acquisitionMode: data.acquisitionMode ?? null,
        mobile: data.mobile ?? null,
        email: data.email ?? null,
        docs: data.docs ?? undefined,
        status: 'SUBMITTED',
      },
    });
  }

  submissions(societyId: string, status?: string) {
    return this.db.seminarSubmission.findMany({
      where: { societyId, ...(status ? { status } : {}) },
      include: { unit: { select: { wing: true, flatNo: true, ownerName: true } } },
      orderBy: { createdAt: 'desc' },
    });
  }

  /** Advocate approves/rejects a submission at the seminar. */
  async decide(id: string, decision: 'APPROVED' | 'REJECTED', note: string | undefined, by?: string) {
    const sub = await this.db.seminarSubmission.findUnique({ where: { id } });
    if (!sub) throw new BadRequestException('Unknown submission');

    const updated = await this.db.seminarSubmission.update({
      where: { id },
      data: { status: decision, advocateNote: note ?? null, decidedBy: by ?? null, decidedAt: new Date() },
    });

    if (decision === 'APPROVED') {
      // Reconcile: fold the owner-declared values into the authoritative record
      // and clear this flat's open discrepancies.
      await this.setOfficeRecord(sub.societyId, sub.unitId, {
        ownerName: sub.declaredOwner,
        coOwners: sub.declaredCoOwners,
        acquisitionMode: sub.acquisitionMode,
        mobile: sub.mobile,
        email: sub.email,
        verified: true,
        note: 'Approved at seminar' + (note ? `: ${note}` : ''),
      }, by);
      await this.db.discrepancy.updateMany({
        where: { unitId: sub.unitId, status: { in: ['OPEN', 'FLAGGED_TO_COMMITTEE'] } },
        data: { status: 'RESOLVED', resolvedAt: new Date(), visibleToMember: false },
      });
    } else {
      // Rejected → make it visible to the member in their mobile login.
      await this.db.discrepancy.upsert({
        where: { unitId_field: { unitId: sub.unitId, field: 'OWNER_NAME' } },
        create: {
          societyId: sub.societyId, unitId: sub.unitId, field: 'OWNER_NAME',
          ownerValue: sub.declaredOwner, status: 'FLAGGED_TO_COMMITTEE',
          visibleToMember: true, note: note ?? 'Rejected at seminar — please provide correct documents',
        },
        update: {
          ownerValue: sub.declaredOwner, status: 'FLAGGED_TO_COMMITTEE',
          visibleToMember: true, note: note ?? 'Rejected at seminar — please provide correct documents',
        },
      });
    }
    return updated;
  }

  // ---------- Member-facing ----------
  /** Discrepancies the logged-in owner should see (matched by their mobile). */
  async memberView(user: { sub?: string }) {
    if (!user?.sub) return [];
    const appUser = await this.prisma.appUser.findUnique({ where: { id: user.sub } });
    if (!appUser?.phone) return [];
    const units = await this.prisma.unit.findMany({
      where: { ownerMobile: appUser.phone, ...(appUser.societyId ? { societyId: appUser.societyId } : {}) },
      select: { id: true },
    });
    if (!units.length) return [];
    return this.db.discrepancy.findMany({
      where: { unitId: { in: units.map((u: any) => u.id) }, visibleToMember: true, status: { not: 'RESOLVED' } },
      include: { unit: { select: { wing: true, flatNo: true } } },
      orderBy: { createdAt: 'desc' },
    });
  }

  /** Summary counts for dashboards. */
  async summary(societyId: string) {
    const [open, submissions, offices, units] = await Promise.all([
      this.db.discrepancy.count({ where: { societyId, status: { in: ['OPEN', 'FLAGGED_TO_COMMITTEE'] } } }),
      this.db.seminarSubmission.count({ where: { societyId, status: 'SUBMITTED' } }),
      this.db.officeRecord.count({ where: { societyId } }),
      this.prisma.unit.count({ where: { societyId } }),
    ]);
    return { openDiscrepancies: open, pendingSubmissions: submissions, officeRecords: offices, units };
  }
}
