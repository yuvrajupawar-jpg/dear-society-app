import { Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class SocietyService {
  constructor(private prisma: PrismaService) {}

  list() {
    return this.prisma.society.findMany({
      orderBy: { createdAt: 'desc' },
      select: { id: true, name: true, regnNo: true, shareValue: true },
    });
  }

  create(data: { name: string; regnNo?: string }) {
    return this.prisma.society.create({ data });
  }
}
