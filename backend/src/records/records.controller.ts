import { Controller, Param, Post, Query, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt.guard';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { RecordsService } from './records.service';

@Controller()
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('COMMITTEE', 'ADMIN', 'LEGAL')
export class RecordsController {
  constructor(private records: RecordsService) {}

  @Post('membership/:id/shares:allot')
  allot(@Param('id') id: string) {
    return this.records.allotShares(id);
  }

  @Post('membership/:id/certificate:generate')
  certificate(@Param('id') id: string) {
    return this.records.generateCertificate(id);
  }

  @Post('registers:generate')
  registers(@Query('societyId') societyId: string, @Query('type') type = 'all') {
    return this.records.generateRegisters(societyId, type);
  }
}
