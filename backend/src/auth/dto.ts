import { IsIn, IsOptional, IsString, Length, Matches } from 'class-validator';

export class RequestOtpDto {
  @IsString()
  @Matches(/^[0-9]{10}$/, { message: 'phone must be a 10-digit number' })
  phone!: string;

  @IsOptional()
  @IsIn(['SMS', 'WHATSAPP', 'EMAIL'])
  channel?: 'SMS' | 'WHATSAPP' | 'EMAIL';
}

export class VerifyOtpDto {
  @IsString()
  @Matches(/^[0-9]{10}$/)
  phone!: string;

  @IsString()
  @Length(6, 6)
  code!: string;
}

// ---- Team / staff (User ID + Password) ----
export class LoginPasswordDto {
  @IsString() @Length(3, 40) username!: string;
  @IsString() @Length(6, 100) password!: string;
}

export class ForgotPasswordDto {
  @IsOptional() @IsString() username?: string;
  @IsOptional() @IsString() email?: string;
}

export class ResetPasswordDto {
  @IsString() token!: string;
  @IsString() @Length(8, 100) password!: string;
}

export class CreateTeamUserDto {
  @IsString() @Length(3, 40) username!: string;
  @IsString() name!: string;
  @IsOptional() @IsString() email?: string;
  @IsOptional() @IsIn(['COMMITTEE', 'STAFF', 'ADMIN']) role?: string;
  @IsOptional() @IsString() phone?: string;
  @IsOptional() @IsString() societyId?: string;
}

export class TeamStatusDto {
  @IsIn(['ACTIVE', 'DISABLED', 'INVITED']) status!: string;
}
