import { BadRequestException, Injectable, NotFoundException, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcryptjs';
import { PrismaService } from '../prisma/prisma.service';
import { NotificationsService } from '../notifications/notifications.service';
import { RequestOtpDto, VerifyOtpDto } from './dto';

@Injectable()
export class AuthService {
  constructor(
    private prisma: PrismaService,
    private jwt: JwtService,
    private notify: NotificationsService,
  ) {}

  private genCode(): string {
    // 6-digit numeric OTP. Uses crypto for non-predictability.
    const n = require('crypto').randomInt(0, 1_000_000);
    return n.toString().padStart(6, '0');
  }

  /**
   * Request an OTP. The AppUser must already exist (created when the society
   * roster is imported). In dev, OTP_DEV_ECHO=true returns the code so you can
   * test without a real SMS/WhatsApp gateway.
   */
  async requestOtp(dto: RequestOtpDto) {
    const user = await this.prisma.appUser.findUnique({ where: { phone: dto.phone } });
    if (!user) {
      throw new BadRequestException(
        'This number is not on the society roster yet. Ask the committee to add you.',
      );
    }
    const code = this.genCode();
    const ttl = Number(process.env.OTP_TTL_SECONDS || 300);
    await this.prisma.otp.create({
      data: {
        userId: user.id,
        codeHash: await bcrypt.hash(code, 8),
        channel: dto.channel || 'WHATSAPP',
        expiresAt: new Date(Date.now() + ttl * 1000),
      },
    });

    // Send via the notification gateway (WhatsApp / SMS / email), or log in dev.
    await this.notify.sendOtp({ phone: dto.phone, email: user.email }, code, dto.channel || 'WHATSAPP');

    const devEcho = process.env.OTP_DEV_ECHO === 'true';
    return {
      sent: true,
      channel: dto.channel || 'WHATSAPP',
      ...(devEcho ? { devCode: code } : {}),
    };
  }

  /** Verify an OTP, activate the user, and issue a JWT. */
  async verifyOtp(dto: VerifyOtpDto) {
    const user = await this.prisma.appUser.findUnique({ where: { phone: dto.phone } });
    if (!user) throw new UnauthorizedException('Unknown user');

    const otp = await this.prisma.otp.findFirst({
      where: { userId: user.id, consumed: false, expiresAt: { gt: new Date() } },
      orderBy: { createdAt: 'desc' },
    });
    if (!otp) throw new UnauthorizedException('No valid OTP — request a new one');

    const ok = await bcrypt.compare(dto.code, otp.codeHash);
    if (!ok) throw new UnauthorizedException('Incorrect code');

    await this.prisma.otp.update({ where: { id: otp.id }, data: { consumed: true } });
    return this.loginByPhone(dto.phone);
  }

  /** Issue a JWT for a roster phone. Used by OTP verify AND silent auth. */
  async loginByPhone(phone: string) {
    const user = await this.prisma.appUser.findUnique({ where: { phone } });
    if (!user) throw new UnauthorizedException('This number is not on the society roster');
    await this.prisma.appUser.update({
      where: { id: user.id },
      data: { status: 'ACTIVE', lastLogin: new Date() },
    });
    const token = await this.jwt.signAsync({ sub: user.id, role: user.role, personId: user.personId, societyId: user.societyId });
    return { token, role: user.role, societyId: user.societyId };
  }

  // ==================== Team / staff auth (User ID + Password) ====================
  // Only COMMITTEE / LEGAL / ADMIN use this. Members (OWNER) use phone + OTP.
  private static STAFF_ROLES = ['COMMITTEE', 'STAFF', 'ADMIN'];

  /** Team login with username + password. */
  async loginPassword(dto: { username: string; password: string }) {
    const username = (dto.username || '').toLowerCase().trim();
    const user = await this.prisma.appUser.findUnique({ where: { username } });
    if (!user || !user.passwordHash) throw new UnauthorizedException('Invalid username or password');
    if (user.status === 'DISABLED') throw new UnauthorizedException('This account is disabled');
    const ok = await bcrypt.compare(dto.password, user.passwordHash);
    if (!ok) throw new UnauthorizedException('Invalid username or password');
    if (!AuthService.STAFF_ROLES.includes(user.role)) {
      throw new UnauthorizedException('Password login is for team accounts. Members log in with mobile + OTP.');
    }
    await this.prisma.appUser.update({
      where: { id: user.id }, data: { status: 'ACTIVE', lastLogin: new Date() },
    });
    const token = await this.jwt.signAsync({ sub: user.id, role: user.role, personId: user.personId, societyId: user.societyId });
    return { token, role: user.role, name: username, societyId: user.societyId };
  }

  /**
   * Admin creates a team account (no password). Generates a "set your password"
   * link (valid 7 days) and emails it; the link is also returned so the admin can
   * share it directly if email isn't configured yet.
   */
  async createTeamUser(dto: { username: string; name: string; email?: string; role?: string; phone?: string; societyId?: string }) {
    const username = (dto.username || '').toLowerCase().trim();
    if (username.length < 3) throw new BadRequestException('Username must be at least 3 characters');
    if (!dto.name || !dto.name.trim()) throw new BadRequestException('Name is required');
    const clash = await this.prisma.appUser.findUnique({ where: { username } });
    if (clash) throw new BadRequestException('That username is already taken');
    const role = (AuthService.STAFF_ROLES.includes(dto.role || '') ? dto.role : 'COMMITTEE') as any;
    // Committee/manager belong to one society; office roles (ADMIN/LEGAL) are global.
    const perSociety = role === 'COMMITTEE';
    let societyId: string | null = null;
    if (perSociety) {
      if (!dto.societyId) throw new BadRequestException('A society is required for committee/manager accounts');
      const soc = await this.prisma.society.findUnique({ where: { id: dto.societyId } });
      if (!soc) throw new BadRequestException('Society not found');
      societyId = dto.societyId;
    }
    const person = await this.prisma.person.create({ data: { name: dto.name, email: dto.email, mobile: dto.phone } });
    const phone = (dto.phone || '').replace(/\D/g, '') || `team-${person.id}`;
    const user = await this.prisma.appUser.create({
      data: { username, role, email: dto.email, phone, personId: person.id, status: 'INVITED', societyId },
    });
    const link = await this.issueResetLink(user.id, 7 * 24 * 3600_000);
    if (dto.email) await this.notify.sendPasswordReset({ email: dto.email }, link, dto.name);
    return { id: user.id, username, role, name: dto.name, status: 'INVITED', inviteLink: link };
  }

  /** List team/staff accounts (admin). Optionally filter by society. */
  async listTeamUsers(societyId?: string) {
    const users = await this.prisma.appUser.findMany({
      where: { role: { in: AuthService.STAFF_ROLES as any }, ...(societyId ? { societyId } : {}) },
      include: { person: true, society: true }, orderBy: [{ role: 'asc' }, { username: 'asc' }],
    });
    return users.map((u: any) => ({
      id: u.id, username: u.username, role: u.role, status: u.status,
      name: u.person?.name ?? '', email: u.email ?? u.person?.email ?? '',
      societyId: u.societyId, society: u.society?.name ?? null,
      lastLogin: u.lastLogin, hasPassword: !!u.passwordHash,
    }));
  }

  /** Enable / disable / re-invite a team account (admin). */
  async setTeamUserStatus(id: string, status: string) {
    if (!['ACTIVE', 'DISABLED', 'INVITED'].includes(status)) throw new BadRequestException('Invalid status');
    const u = await this.prisma.appUser.findUnique({ where: { id } });
    if (!u) throw new NotFoundException('User not found');
    await this.prisma.appUser.update({ where: { id }, data: { status: status as any } });
    return { id, status };
  }

  /** Re-send a set/reset-password link for a team account (admin). */
  async resendInvite(id: string) {
    const u = await this.prisma.appUser.findUnique({ where: { id }, include: { person: true } });
    if (!u) throw new NotFoundException('User not found');
    const link = await this.issueResetLink(u.id, 7 * 24 * 3600_000);
    const email = u.email || u.person?.email;
    if (email) await this.notify.sendPasswordReset({ email }, link, u.person?.name ?? undefined);
    return { id, inviteLink: link };
  }

  /** Delete a team account (admin). The primary `admin` account is protected. */
  async deleteTeamUser(id: string) {
    const u = await this.prisma.appUser.findUnique({ where: { id } });
    if (!u) throw new NotFoundException('User not found');
    if (u.username === 'admin') throw new BadRequestException('The primary admin account cannot be deleted');
    await this.prisma.otp.deleteMany({ where: { userId: id } });
    await this.prisma.passwordReset.deleteMany({ where: { userId: id } });
    await this.prisma.appUser.delete({ where: { id } });
    return { deleted: true };
  }

  /** Create a password-reset token and return the link. */
  private async issueResetLink(userId: string, ttlMs: number) {
    const raw = require('crypto').randomBytes(24).toString('hex');
    await this.prisma.passwordReset.create({
      data: { userId, tokenHash: await bcrypt.hash(raw, 8), expiresAt: new Date(Date.now() + ttlMs) },
    });
    const base = process.env.APP_BASE_URL || 'https://app.dearsociety.in';
    return `${base}/reset?token=${raw}`;
  }

  /** Forgot password: email a reset link. Always returns a generic message. */
  async forgotPassword(dto: { username?: string; email?: string }) {
    const idf = (dto.username || dto.email || '').toLowerCase().trim();
    if (idf) {
      const user = await this.prisma.appUser.findFirst({
        where: { OR: [{ username: idf }, { email: idf }], NOT: { passwordHash: null } },
        include: { person: true },
      });
      if (user) {
        const raw = require('crypto').randomBytes(24).toString('hex');
        await this.prisma.passwordReset.create({
          data: { userId: user.id, tokenHash: await bcrypt.hash(raw, 8), expiresAt: new Date(Date.now() + 3600_000) },
        });
        const base = process.env.APP_BASE_URL || 'https://app.dearsociety.in';
        const link = `${base}/reset?token=${raw}`;
        await this.notify.sendPasswordReset({ email: user.email || user.person?.email }, link, user.person?.name ?? undefined);
      }
    }
    return { sent: true, message: 'If that account exists, a password-reset link has been emailed.' };
  }

  /** Reset password using the token from the email link. */
  async resetPassword(dto: { token: string; password: string }) {
    if (!dto.password || dto.password.length < 8) throw new BadRequestException('Password must be at least 8 characters');
    const candidates = await this.prisma.passwordReset.findMany({
      where: { usedAt: null, expiresAt: { gt: new Date() } },
      orderBy: { createdAt: 'desc' }, take: 100,
    });
    let match: (typeof candidates)[number] | null = null;
    for (const c of candidates) {
      if (await bcrypt.compare(dto.token, c.tokenHash)) { match = c; break; }
    }
    if (!match) throw new BadRequestException('This reset link is invalid or has expired. Request a new one.');
    await this.prisma.appUser.update({ where: { id: match.userId }, data: { passwordHash: await bcrypt.hash(dto.password, 10) } });
    await this.prisma.passwordReset.update({ where: { id: match.id }, data: { usedAt: new Date() } });
    return { reset: true };
  }
}
