import { Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class SocietyService {
  constructor(private prisma: PrismaService) {}

  /** Committee (societyId set) sees only their society; office sees all. */
  list(user?: { role?: string; societyId?: string | null }) {
    const where = user && user.societyId ? { id: user.societyId } : {};
    return this.prisma.society.findMany({
      where,
      orderBy: { createdAt: 'desc' },
      select: { id: true, name: true, regnNo: true, shareValue: true },
    });
  }

  create(data: { name: string; regnNo?: string }) {
    return this.prisma.society.create({ data });
  }
}
