import { Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class MembersService {
  constructor(private prisma: PrismaService) {}

  /** Committee dashboard tile: member vs non-member vs pending. */
  async statusSummary(societyId: string) {
    const units = await this.prisma.unit.count({ where: { societyId } });
    const members = await this.prisma.membership.count({
      where: { societyId, status: 'CURRENT' },
    });
    const pending = await this.prisma.membership.count({
      where: { societyId, status: 'DRAFT' },
    });
    return {
      units,
      members,
      pending,
      nonMembers: Math.max(units - members - pending, 0),
    };
  }

  list(societyId: string) {
    return this.prisma.membership.findMany({
      where: { societyId },
      include: { person: true, unit: true },
      orderBy: { createdAt: 'desc' },
    });
  }

  get(id: string) {
    return this.prisma.membership.findUnique({
      where: { id },
      include: { person: true, unit: true, shares: true, nominations: true, cases: true },
    });
  }
}
