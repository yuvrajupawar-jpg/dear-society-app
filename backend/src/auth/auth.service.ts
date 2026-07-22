import { BadRequestException, Injectable, UnauthorizedException } from '@nestjs/common';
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
    const token = await this.jwt.signAsync({ sub: user.id, role: user.role, personId: user.personId });
    return { token, role: user.role };
  }

  // ==================== Team / staff auth (User ID + Password) ====================
  // Only COMMITTEE / LEGAL / ADMIN use this. Members (OWNER) use phone + OTP.
  private static STAFF_ROLES = ['COMMITTEE', 'LEGAL', 'ADMIN'];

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
    const token = await this.jwt.signAsync({ sub: user.id, role: user.role, personId: user.personId });
    return { token, role: user.role, name: username };
  }

  /** Create a team/staff account (admin only). */
  async createTeamUser(dto: { username: string; password: string; name: string; email?: string; role?: string; phone?: string }) {
    const username = (dto.username || '').toLowerCase().trim();
    if (username.length < 3) throw new BadRequestException('Username must be at least 3 characters');
    if ((dto.password || '').length < 8) throw new BadRequestException('Password must be at least 8 characters');
    const clash = await this.prisma.appUser.findUnique({ where: { username } });
    if (clash) throw new BadRequestException('That username is already taken');
    const role = (AuthService.STAFF_ROLES.includes(dto.role || '') ? dto.role : 'COMMITTEE') as any;
    const person = await this.prisma.person.create({ data: { name: dto.name, email: dto.email, mobile: dto.phone } });
    const phone = (dto.phone || '').replace(/\D/g, '') || `team-${person.id}`;
    const user = await this.prisma.appUser.create({
      data: {
        username, passwordHash: await bcrypt.hash(dto.password, 10),
        role, email: dto.email, phone, personId: person.id, status: 'ACTIVE',
      },
    });
    return { id: user.id, username, role, name: dto.name };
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
