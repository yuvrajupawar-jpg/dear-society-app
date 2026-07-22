import { Body, Controller, Get, Post, UseGuards } from '@nestjs/common';
import { IsOptional, IsString, MinLength } from 'class-validator';
import { JwtAuthGuard } from '../auth/jwt.guard';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { SocietyService } from './society.service';

class CreateSocietyDto {
  @IsString() @MinLength(3) name!: string;
  @IsOptional() @IsString() regnNo?: string;
}

@Controller('societies')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('COMMITTEE', 'ADMIN', 'LEGAL')
export class SocietyController {
  constructor(private society: SocietyService) {}

  @Get()
  list() {
    return this.society.list();
  }

  @Post()
  create(@Body() dto: CreateSocietyDto) {
    return this.society.create(dto);
  }
}
