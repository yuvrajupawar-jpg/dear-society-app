import { Injectable } from '@nestjs/common';
import { join } from 'path';
import { writeFileSync } from 'fs';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class BannersService {
  constructor(private prisma: PrismaService) {}

  /** Persist an uploaded banner image to /uploads and return its public URI. */
  saveImage(file: { originalname?: string; buffer: Buffer }) {
    const safe = (file.originalname || 'banner').replace(/[^a-zA-Z0-9._-]/g, '_');
    const name = `banner_${Date.now()}_${safe}`;
    writeFileSync(join(process.cwd(), 'uploads', name), file.buffer);
    return { imageUri: `/uploads/${name}` };
  }

  active() {
    return this.prisma.banner.findMany({ where: { active: true }, orderBy: { sortOrder: 'asc' } });
  }
  all() {
    return this.prisma.banner.findMany({ orderBy: { sortOrder: 'asc' } });
  }
  create(data: any) {
    return this.prisma.banner.create({ data });
  }
  update(id: string, data: any) {
    return this.prisma.banner.update({ where: { id }, data });
  }
  remove(id: string) {
    return this.prisma.banner.delete({ where: { id } });
  }
  async reorder(ids: string[]) {
    await Promise.all(ids.map((id, i) => this.prisma.banner.update({ where: { id }, data: { sortOrder: i } })));
    return { ok: true };
  }

  /** Static home content (services, socials, stats). Edit here or move to DB later. */
  async homeContent() {
    return {
      banners: await this.active(),
      werunsocieties: ['Software & Mobile', 'Bye-Laws Consulting', 'Recovery of Dues', 'Minutes Writing',
        'Nomination & Will', 'Manager Training', 'Accounting', 'Reply to Govt Authorities'],
      expertise: ['Deemed Conveyance', 'CHS Registration', 'Apartment to CHS', '7/12 Extract'],
      knowledge: ['FAQ', 'Election CHS', 'Appendix', 'Bye-Laws', 'Acts & Rules', 'Transfer of Shares'],
      contact: { phone: '9175733957', landline: '020-41231254', whatsapp: '+919175733957', email: 'contact@dearsociety.in' },
      socials: { youtube: '@DearSociety', instagram: '@dearsocietymh', linkedin: 'dear-societyin', twitter: '@DearSociety20' },
      stats: { clients: '1,000+', societies: '500+', registrations: '300+', conveyance: '200+' },
      website: 'https://dearsociety.in',
    };
  }
}
