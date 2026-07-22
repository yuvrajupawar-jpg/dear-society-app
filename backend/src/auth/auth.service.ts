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
}
