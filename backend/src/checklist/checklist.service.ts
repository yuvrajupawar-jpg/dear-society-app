import { Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class ChecklistService {
  constructor(private prisma: PrismaService) {}

  items() {
    return this.prisma.checklistItem.findMany({ orderBy: { sortOrder: 'asc' } });
  }
  createItem(data: any) {
    return this.prisma.checklistItem.create({ data });
  }
  updateItem(id: string, data: any) {
    return this.prisma.checklistItem.update({ where: { id }, data });
  }
  removeItem(id: string) {
    return this.prisma.checklistItem.delete({ where: { id } });
  }

  /** Committee/owner responds to a checklist item for a membership. */
  respond(itemId: string, data: { membershipId: string; answerText?: string; answerDate?: string; proofUri?: string; status?: string }) {
    return this.prisma.checklistResponse.create({
      data: {
        itemId,
        membershipId: data.membershipId,
        answerText: data.answerText,
        answerDate: data.answerDate ? new Date(data.answerDate) : undefined,
        proofUri: data.proofUri,
        status: (data.status as any) ?? 'PROVIDED',
      },
    });
  }

  responses(membershipId: string) {
    return this.prisma.checklistResponse.findMany({
      where: { membershipId }, include: { item: true },
    });
  }
}
