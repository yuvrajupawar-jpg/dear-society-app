import { Body, Controller, Param, Post, Query, UseGuards } from '@nestjs/common';
import { IsOptional, IsString } from 'class-validator';
import { JwtAuthGuard } from '../auth/jwt.guard';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { CasesService } from './cases.service';

class ClassifyDto { @IsString() unitId!: string; }
class ReferDto { @IsOptional() @IsString() note?: string; }

@Controller('cases')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('COMMITTEE', 'ADMIN', 'LEGAL')
export class CasesController {
  constructor(private cases: CasesService) {}

  @Post('classify')
  classify(@Body() dto: ClassifyDto) {
    return this.cases.classify(dto.unitId);
  }

  @Post(':id/approve')
  approve(@Param('id') id: string) {
    return this.cases.approve(id);
  }

  @Post(':id/refer')
  refer(@Param('id') id: string, @Body() dto: ReferDto) {
    return this.cases.refer(id, dto.note);
  }

  @Post(':id/form')
  form(@Param('id') id: string, @Query('type') type: 'Y4' | 'Y5' | 'Y5A') {
    return this.cases.generateForm(id, type);
  }
}
