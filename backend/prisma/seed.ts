import { PrismaClient } from '@prisma/client';
import * as bcrypt from 'bcryptjs';
const prisma = new PrismaClient();

/**
 * Ensure the team/staff password logins exist. Idempotent — safe to run on every
 * deploy. Members use phone + OTP; team (ADMIN/COMMITTEE/LEGAL) use ID + password.
 * Set SEED_ADMIN_PASSWORD in the environment to control the initial password.
 */
async function ensureTeamLogins() {
  const pw = process.env.SEED_ADMIN_PASSWORD || 'ChangeMe@123';
  // Office admin (global): manages all societies + users.
  if (!(await prisma.appUser.findUnique({ where: { username: 'admin' } }))) {
    const p = await prisma.person.create({ data: { name: 'Administrator' } });
    await prisma.appUser.create({
      data: { username: 'admin', passwordHash: await bcrypt.hash(pw, 10), role: 'ADMIN', phone: 'admin-root', status: 'ACTIVE', personId: p.id },
    });
    // eslint-disable-next-line no-console
    console.log(`Office admin ready — username: admin · password: ${pw} (CHANGE THIS).`);
  }
  // Office staff (global): processes across all societies, no user management.
  if (!(await prisma.appUser.findUnique({ where: { username: 'staff' } }))) {
    const p = await prisma.person.create({ data: { name: 'Office Staff' } });
    await prisma.appUser.create({
      data: { username: 'staff', passwordHash: await bcrypt.hash(pw, 10), role: 'STAFF', phone: 'office-staff', status: 'ACTIVE', personId: p.id },
    });
  }
  // Demo society committee (scoped to the demo society) — for testing.
  const society = await prisma.society.findFirst();
  const committee = await prisma.appUser.findFirst({ where: { phone: '9999999999' } });
  if (committee) {
    await prisma.appUser.update({
      where: { id: committee.id },
      data: {
        username: committee.username ?? 'committee',
        passwordHash: committee.passwordHash ?? (await bcrypt.hash(pw, 10)),
        societyId: society?.id ?? committee.societyId,
      },
    });
  }
}

// Minimal seed so you can log in immediately in dev.
async function main() {
  await ensureTeamLogins(); // always runs (idempotent)
  if ((await prisma.society.count()) > 0) {
    // eslint-disable-next-line no-console
    console.log('Already seeded — skipping demo data.');
    return;
  }
  const society = await prisma.society.create({
    data: { name: 'Demo Co-operative Housing Society Ltd.', regnNo: 'PNA/DEMO/2026', shareValue: 50 },
  });

  const unit = await prisma.unit.create({
    data: {
      societyId: society.id, wing: 'A', flatNo: '101', area: 560,
      ownerName: 'Ramesh Krishna Patil', ownerMobile: '9876543210',
    },
  });

  const person = await prisma.person.create({
    data: {
      surname: 'Patil', firstName: 'Ramesh', middleName: 'Krishna',
      name: 'Ramesh Krishna Patil', occupation: 'Service', mobile: '9876543210',
    },
  });

  await prisma.membership.create({
    data: {
      societyId: society.id, unitId: unit.id, personId: person.id,
      type: 'MEMBER', status: 'CURRENT', origin: 'PRE', memberNo: 'M-001',
    },
  });

  // Owner login (verify with the devCode returned by /auth/request-otp)
  await prisma.appUser.create({
    data: { personId: person.id, role: 'OWNER', phone: '9876543210', status: 'INVITED' },
  });

  // Committee login
  await prisma.appUser.create({
    data: { role: 'COMMITTEE', phone: '9999999999', status: 'INVITED' },
  });

  // Home banners
  await prisma.banner.createMany({
    data: [
      { imageUri: '/uploads/banner1.jpg', title: 'Housing Society Service', linkTarget: 'get-quote', sortOrder: 0, active: true },
      { imageUri: '/uploads/banner2.jpg', title: 'MahaRERA & Consumer', linkTarget: 'legal', sortOrder: 1, active: true },
    ],
  });

  // Required-documents checklist, grounded in Rule 106C-4/5/6 & the bye-laws.
  // appliesTo: ALL (every applicant) or a case tag (TRANSFER / DEATH / DEATH_HEIRSHIP / ASSOCIATE / GIFT / RELEASE).
  await prisma.checklistItem.createMany({
    data: [
      // Common — every applicant (Rule 106C-4)
      { label: 'Registered agreement / sale deed (certified copy)', answerType: 'DOCUMENT', required: true, helpText: 'Ownership instrument — Rule 106C-4(b)', appliesTo: 'ALL', sortOrder: 0 },
      { label: 'Index-II of the registered document', answerType: 'DOCUMENT', required: true, helpText: 'Proof of registration', appliesTo: 'ALL', sortOrder: 1 },
      { label: 'PAN card', answerType: 'DOCUMENT', required: true, helpText: 'KYC', appliesTo: 'ALL', sortOrder: 2 },
      { label: 'Aadhaar / photo ID', answerType: 'DOCUMENT', required: true, helpText: 'KYC', appliesTo: 'ALL', sortOrder: 3 },
      { label: 'Passport-size photograph', answerType: 'DOCUMENT', required: true, appliesTo: 'ALL', sortOrder: 4 },
      { label: 'Entrance fee ₹500 + share money (min 5 × ₹50)', answerType: 'DOCUMENT', required: true, helpText: 'Rule 106C-4(a)', appliesTo: 'ALL', sortOrder: 5 },
      // Gift / release
      { label: 'Registered Gift Deed', answerType: 'DOCUMENT', required: true, helpText: 'If acquired by gift — Rule 106C-4', appliesTo: 'GIFT', sortOrder: 6 },
      { label: 'Registered Release / Relinquishment Deed', answerType: 'DOCUMENT', required: true, appliesTo: 'RELEASE', sortOrder: 7 },
      // Transfer (Bye-law 37)
      { label: "Transferor's share certificate", answerType: 'DOCUMENT', required: true, helpText: 'Transfer — Bye-law 37', appliesTo: 'TRANSFER', sortOrder: 8 },
      { label: 'NOC / dues clearance', answerType: 'DOCUMENT', required: true, appliesTo: 'TRANSFER', sortOrder: 9 },
      // Death — provisional / heirs (Rule 106C-6)
      { label: 'Death certificate', answerType: 'DOCUMENT', required: true, helpText: 'Rule 106C-6', appliesTo: 'DEATH', sortOrder: 10 },
      { label: "Deceased member's share certificate", answerType: 'DOCUMENT', required: true, appliesTo: 'DEATH', sortOrder: 11 },
      { label: 'Indemnity bond', answerType: 'DOCUMENT', required: true, helpText: 'Form Y-4 / Y-5', appliesTo: 'DEATH', sortOrder: 12 },
      { label: 'Registered Family Arrangement deed', answerType: 'DOCUMENT', required: true, helpText: 'No nomination — Rule 106C-6(2) / Y-5', appliesTo: 'DEATH_HEIRSHIP', sortOrder: 13 },
      { label: 'Heirship / succession certificate', answerType: 'DOCUMENT', required: false, helpText: 'If disputed', appliesTo: 'DEATH_HEIRSHIP', sortOrder: 14 },
      // Associate (Rule 106C-5)
      { label: "Member's written recommendation", answerType: 'DOCUMENT', required: true, helpText: 'Associate — Rule 106C-5 / Y-5A', appliesTo: 'ASSOCIATE', sortOrder: 15 },
      { label: 'Relationship proof with the member', answerType: 'DOCUMENT', required: true, appliesTo: 'ASSOCIATE', sortOrder: 16 },
    ],
  });

  // eslint-disable-next-line no-console
  console.log('Seeded. Owner phone 9876543210, Committee phone 9999999999. Society:', society.id);
}

main().finally(() => prisma.$disconnect());
