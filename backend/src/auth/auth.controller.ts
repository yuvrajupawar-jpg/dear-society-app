import { Body, Controller, Delete, Get, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { AuthService } from './auth.service';
import { SilentAuthService } from './silent-auth.service';
import { JwtAuthGuard } from './jwt.guard';
import { RolesGuard } from './roles.guard';
import { Roles } from './roles.decorator';
import {
  RequestOtpDto, VerifyOtpDto,
  LoginPasswordDto, ForgotPasswordDto, ResetPasswordDto, CreateTeamUserDto, TeamStatusDto,
} from './dto';

@Controller('auth')
export class AuthController {
  constructor(
    private auth: AuthService,
    private silent: SilentAuthService,
  ) {}

  // ---- Team / staff: User ID + Password (COMMITTEE / LEGAL / ADMIN) ----
  @Throttle({ default: { limit: 10, ttl: 60000 } })
  @Post('login-password')
  loginPassword(@Body() dto: LoginPasswordDto) {
    return this.auth.loginPassword(dto);
  }

  @Throttle({ default: { limit: 5, ttl: 60000 } })
  @Post('forgot-password')
  forgotPassword(@Body() dto: ForgotPasswordDto) {
    return this.auth.forgotPassword(dto);
  }

  @Throttle({ default: { limit: 8, ttl: 60000 } })
  @Post('reset-password')
  resetPassword(@Body() dto: ResetPasswordDto) {
    return this.auth.resetPassword(dto);
  }

  // ---- Team-user management (office ADMIN only) ----
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN')
  @Post('team/create')
  createTeamUser(@Body() dto: CreateTeamUserDto) {
    return this.auth.createTeamUser(dto);
  }

  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN')
  @Get('team')
  listTeamUsers(@Query('societyId') societyId?: string) {
    return this.auth.listTeamUsers(societyId);
  }

  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN')
  @Patch('team/:id/status')
  setTeamUserStatus(@Param('id') id: string, @Body() dto: TeamStatusDto) {
    return this.auth.setTeamUserStatus(id, dto.status);
  }

  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN')
  @Post('team/:id/resend')
  resendInvite(@Param('id') id: string) {
    return this.auth.resendInvite(id);
  }

  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN')
  @Delete('team/:id')
  deleteTeamUser(@Param('id') id: string) {
    return this.auth.deleteTeamUser(id);
  }

  // ---- silent (OTP-less) verification: FIRST choice ----
  @Post('silent/start')
  silentStart(@Body() body: { phone?: string }) {
    return this.silent.start(body.phone);
  }

  @Post('silent/complete')
  silentComplete(@Body() body: any) {
    return this.silent.complete(body);
  }

  // ---- OTP fallback (rate-limited to stop brute-force) ----
  @Throttle({ default: { limit: 5, ttl: 60000 } }) // 5 OTP requests/min/IP
  @Post('request-otp')
  requestOtp(@Body() dto: RequestOtpDto) {
    return this.auth.requestOtp(dto);
  }

  @Throttle({ default: { limit: 8, ttl: 60000 } }) // 8 verify attempts/min/IP
  @Post('verify-otp')
  verifyOtp(@Body() dto: VerifyOtpDto) {
    return this.auth.verifyOtp(dto);
  }
}
