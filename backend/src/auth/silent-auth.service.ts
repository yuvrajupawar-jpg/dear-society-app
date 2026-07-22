import { BadRequestException, Injectable, Logger, UnauthorizedException } from '@nestjs/common';
import { AuthService } from './auth.service';

/**
 * Silent (OTP-less) number verification — FIRST-CHOICE login.
 * Provider is selected by env SILENT_AUTH_PROVIDER:
 *   - none       : disabled → the app falls back to one-tap OTP
 *   - truecaller : Truecaller SDK on the device returns a token → we verify it
 *   - sna        : carrier Silent Network Auth (device on mobile data) via a provider
 *
 * The verify* methods are scaffolded with the exact provider call to fill in.
 * Until configured they throw, so the app cleanly falls back to OTP.
 */
@Injectable()
export class SilentAuthService {
  private log = new Logger('SilentAuth');
  private provider = process.env.SILENT_AUTH_PROVIDER || 'none';

  /** Tell the app whether to attempt silent auth, and how. */
  async start(phone?: string) {
    if (this.provider === 'none') return { available: false };
    if (this.provider === 'truecaller') return { available: true, mode: 'truecaller' };
    if (this.provider === 'sna') {
      // Create a verification session with your SNA provider and return its URL.
      // The device must open authUrl OVER MOBILE DATA so the carrier can identify the SIM.
      // const r = await fetch(process.env.SNA_START_URL!, { method:'POST', headers:{...}, body: JSON.stringify({ phone }) });
      // const s = await r.json(); return { available:true, mode:'sna', sessionId: s.id, authUrl: s.url };
      return { available: true, mode: 'sna', sessionId: 'TODO', authUrl: process.env.SNA_AUTH_URL || '' };
    }
    return { available: false };
  }

  constructor(private auth: AuthService) {}

  /** Complete silent verification and issue our JWT. */
  async complete(payload: { mode?: string; phone?: string; token?: string; sessionId?: string }) {
    let phone: string | undefined;
    if (this.provider === 'truecaller') {
      phone = await this.verifyTruecaller(payload.token);
    } else if (this.provider === 'sna') {
      phone = await this.verifySna(payload.sessionId);
    } else {
      throw new BadRequestException('Silent auth is not enabled');
    }
    if (!phone) throw new UnauthorizedException('Number could not be verified');
    return this.auth.loginByPhone(this.tenDigit(phone));
  }

  private async verifyTruecaller(accessToken?: string): Promise<string | undefined> {
    if (!accessToken) throw new BadRequestException('Missing Truecaller token');
    // Exchange the SDK access token for the verified phone number:
    // const r = await fetch('https://oauth-account-noneu.truecaller.com/v1/userinfo',
    //   { headers: { Authorization: `Bearer ${accessToken}` } });
    // if (!r.ok) throw new UnauthorizedException('Truecaller verification failed');
    // const j = await r.json(); return j.phone_number;
    this.log.warn('Truecaller verification not configured');
    throw new Error('Configure Truecaller verification in SilentAuthService.verifyTruecaller');
  }

  private async verifySna(sessionId?: string): Promise<string | undefined> {
    if (!sessionId) throw new BadRequestException('Missing SNA session');
    // Verify the session with your carrier-SNA provider and return the MSISDN:
    // const r = await fetch(`${process.env.SNA_VERIFY_URL}/${sessionId}`, { headers: {...} });
    // const j = await r.json(); return j.phoneNumber;
    this.log.warn('SNA verification not configured');
    throw new Error('Configure SNA verification in SilentAuthService.verifySna');
  }

  private tenDigit(p: string) {
    const d = String(p).replace(/\D/g, '');
    return d.length > 10 ? d.slice(-10) : d;
  }
}
