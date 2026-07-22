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
