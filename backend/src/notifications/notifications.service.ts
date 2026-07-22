import { Injectable, Logger } from '@nestjs/common';

/**
 * Notification gateway with pluggable providers, selected by env:
 *   NOTIFY_WHATSAPP = meta | none   (WhatsApp Cloud API)
 *   NOTIFY_SMS      = msg91 | none   (MSG91 Flow API)
 *   NOTIFY_EMAIL    = smtp | none    (nodemailer)
 * When nothing is configured it logs (so dev flows keep working). Every send is
 * wrapped so a gateway failure never breaks the app flow.
 *
 * NOTE: WhatsApp/SMS OTP & transactional messages usually require pre-approved
 * templates. Plain text is implemented here for simplicity; swap to your
 * approved template names/ids in production.
 */
@Injectable()
export class NotificationsService {
  private log = new Logger('Notifications');
  private wa = process.env.NOTIFY_WHATSAPP || 'none';
  private sms = process.env.NOTIFY_SMS || 'none';
  private email = process.env.NOTIFY_EMAIL || 'none';
  private appLink = process.env.APP_LINK || '';

  async sendOtp(to: { phone?: string | null; email?: string | null }, code: string, channel?: string) {
    const text = `Your Dear Society OTP is ${code}. Valid for 5 minutes.`;
    // For Android SMS auto-read (Retriever API), the SMS must end with the app's
    // 11-char signature hash. Put ANDROID_SMS_HASH into your MSG91 OTP template.
    const hash = process.env.ANDROID_SMS_HASH || '';
    const smsText = `<#> Dear Society OTP ${code}${hash ? ' ' + hash : ''}`;
    try {
      if (channel === 'WHATSAPP' && this.wa === 'meta' && to.phone) return await this.whatsapp(to.phone, text);
      if (this.sms === 'msg91' && to.phone) return await this.msg91(to.phone, { OTP: code }, process.env.MSG91_OTP_TEMPLATE_ID);
      if (this.wa === 'meta' && to.phone) return await this.whatsapp(to.phone, text);
      if (this.email === 'smtp' && to.email) return await this.smtp(to.email, 'Your OTP', text);
    } catch (e: any) { this.log.warn(`sendOtp failed: ${e?.message}`); }
    this.log.log(`OTP → ${to.phone ?? to.email} (no gateway configured — logged). SMS text: "${smsText}"`);
  }

  async sendInvite(to: { phone?: string | null; email?: string | null }, society: string) {
    const text = `Welcome to ${society} on Dear Society. Open the app and log in with your mobile to activate your account. ${this.appLink}`.trim();
    try {
      if (this.wa === 'meta' && to.phone) return await this.whatsapp(to.phone, text);
      if (this.sms === 'msg91' && to.phone) return await this.msg91(to.phone, { VAR1: society }, process.env.MSG91_INVITE_TEMPLATE_ID);
      if (this.email === 'smtp' && to.email) return await this.smtp(to.email, `Welcome to ${society}`, text);
    } catch (e: any) { this.log.warn(`sendInvite failed: ${e?.message}`); }
    this.log.log(`Invite → ${to.phone ?? to.email} for ${society}`);
  }

  async sendApproved(to: { phone?: string | null }, memberNo: string) {
    const text = `Your membership is approved. Member No: ${memberNo}. — Dear Society`;
    try {
      if (this.sms === 'msg91' && to.phone) return await this.msg91(to.phone, { VAR1: memberNo }, process.env.MSG91_APPROVED_TEMPLATE_ID);
      if (this.wa === 'meta' && to.phone) return await this.whatsapp(to.phone, text);
    } catch (e: any) { this.log.warn(`sendApproved failed: ${e?.message}`); }
    this.log.log(`Approved → ${to.phone} (${memberNo})`);
  }

  /** Password-reset email for team/staff accounts. Emails a reset link. */
  async sendPasswordReset(to: { email?: string | null }, link: string, name?: string) {
    const text =
      `Hi ${name || 'there'},\n\n` +
      `We received a request to reset your Dear Society team password.\n` +
      `Open this link to set a new password (valid for 1 hour):\n\n${link}\n\n` +
      `If you didn't request this, you can ignore this email.\n\n— Dear Society`;
    try {
      if (this.email === 'smtp' && to.email) return await this.smtp(to.email, 'Reset your Dear Society password', text);
    } catch (e: any) { this.log.warn(`sendPasswordReset failed: ${e?.message}`); }
    // No email gateway configured yet: log the link so it is testable in the pilot.
    this.log.log(`Password reset → ${to.email ?? '(no email)'} · link: ${link}`);
  }

  // ---------- providers ----------
  private async whatsapp(phone: string, text: string) {
    const id = process.env.WHATSAPP_PHONE_ID, token = process.env.WHATSAPP_TOKEN;
    if (!id || !token) throw new Error('WhatsApp not configured');
    const res = await fetch(`https://graph.facebook.com/v20.0/${id}/messages`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ messaging_product: 'whatsapp', to: this.e164(phone), type: 'text', text: { body: text } }),
    });
    if (!res.ok) throw new Error(`WhatsApp ${res.status} ${await res.text()}`);
    this.log.log(`WhatsApp sent → ${phone}`);
  }

  private async msg91(phone: string, vars: Record<string, string>, templateId?: string) {
    const authkey = process.env.MSG91_AUTHKEY;
    if (!authkey || !templateId) throw new Error('MSG91 not configured');
    const res = await fetch('https://control.msg91.com/api/v5/flow/', {
      method: 'POST',
      headers: { authkey, 'Content-Type': 'application/json' },
      body: JSON.stringify({ template_id: templateId, recipients: [{ mobiles: this.e164(phone).replace('+', ''), ...vars }] }),
    });
    if (!res.ok) throw new Error(`MSG91 ${res.status} ${await res.text()}`);
    this.log.log(`SMS sent → ${phone}`);
  }

  private async smtp(to: string, subject: string, text: string) {
    if (!process.env.SMTP_HOST) throw new Error('SMTP not configured');
    const nodemailer = await import('nodemailer');
    const transport = nodemailer.createTransport({
      host: process.env.SMTP_HOST,
      port: Number(process.env.SMTP_PORT || 587),
      secure: process.env.SMTP_SECURE === 'true',
      auth: process.env.SMTP_USER ? { user: process.env.SMTP_USER, pass: process.env.SMTP_PASS } : undefined,
    });
    await transport.sendMail({ from: process.env.SMTP_FROM || 'no-reply@dearsociety.in', to, subject, text });
    this.log.log(`Email sent → ${to}`);
  }

  /** Normalise an Indian mobile to E.164 (+91XXXXXXXXXX). */
  private e164(phone: string) {
    const p = String(phone).replace(/\D/g, '');
    if (p.startsWith('91') && p.length === 12) return `+${p}`;
    if (p.length === 10) return `+91${p}`;
    return `+${p}`;
  }
}
