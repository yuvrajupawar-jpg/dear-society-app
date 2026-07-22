import { Body, Controller, Post } from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { AuthService } from './auth.service';
import { SilentAuthService } from './silent-auth.service';
import { RequestOtpDto, VerifyOtpDto } from './dto';

@Controller('auth')
export class AuthController {
  constructor(
    private auth: AuthService,
    private silent: SilentAuthService,
  ) {}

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
