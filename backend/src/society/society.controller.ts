import { Body, Controller, Get, Post, UseGuards } from '@nestjs/common';
import { IsOptional, IsString, MinLength } from 'class-validator';
import { JwtAuthGuard, JwtUser } from '../auth/jwt.guard';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { CurrentUser } from '../auth/current-user.decorator';
import { SocietyService } from './society.service';

class CreateSocietyDto {
  @IsString() @MinLength(3) name!: string;
  @IsOptional() @IsString() regnNo?: string;
}

@Controller('societies')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('COMMITTEE', 'ADMIN', 'STAFF')
export class SocietyController {
  constructor(private society: SocietyService) {}

  // Committee sees only their society; office (ADMIN/STAFF) sees all.
  @Get()
  list(@CurrentUser() user: JwtUser) {
    return this.society.list(user);
  }

  // Only office admin creates societies.
  @Roles('ADMIN')
  @Post()
  create(@Body() dto: CreateSocietyDto) {
    return this.society.create(dto);
  }
}
