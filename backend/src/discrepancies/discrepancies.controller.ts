import {
  Body, Controller, Get, Param, Patch, Post, Query, UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard, JwtUser } from '../auth/jwt.guard';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { CurrentUser } from '../auth/current-user.decorator';
import { DiscrepanciesService } from './discrepancies.service';

@Controller('discrepancies')
@UseGuards(JwtAuthGuard, RolesGuard)
export class DiscrepanciesController {
  constructor(private svc: DiscrepanciesService) {}

  // ---- Office authoritative record (office staff) ----
  @Post('office-record')
  @Roles('ADMIN', 'STAFF')
  setOfficeRecord(
    @Query('societyId') societyId: string,
    @Query('unitId') unitId: string,
    @Body() body: any,
    @CurrentUser() user: JwtUser,
  ) {
    return this.svc.setOfficeRecord(societyId, unitId, body, user.sub);
  }

  // ---- Run committee-vs-office comparison ----
  @Post('compare')
  @Roles('ADMIN', 'STAFF', 'COMMITTEE')
  compare(@Query('societyId') societyId: string) {
    return this.svc.compare(societyId);
  }

  // ---- Committee / office view of flagged discrepancies ----
  @Get()
  @Roles('ADMIN', 'STAFF', 'COMMITTEE')
  list(@Query('societyId') societyId: string, @Query('status') status?: string) {
    return this.svc.list(societyId, status);
  }

  @Patch(':id')
  @Roles('ADMIN', 'STAFF', 'COMMITTEE')
  update(@Param('id') id: string, @Body() body: any) {
    return this.svc.updateDiscrepancy(id, body);
  }

  @Get('summary')
  @Roles('ADMIN', 'STAFF', 'COMMITTEE')
  summary(@Query('societyId') societyId: string) {
    return this.svc.summary(societyId);
  }

  // ---- Seminar submissions ----
  @Post('submit')
  @Roles('OWNER', 'COMMITTEE', 'ADMIN', 'STAFF')
  submit(
    @Query('unitId') unitId: string,
    @Body() body: any,
    @CurrentUser() user: JwtUser,
    @Query('societyId') societyId?: string,
  ) {
    return this.svc.submit(societyId ?? user.societyId ?? undefined, unitId, user.sub, body);
  }

  @Get('submissions')
  @Roles('ADMIN', 'STAFF', 'COMMITTEE')
  submissions(@Query('societyId') societyId: string, @Query('status') status?: string) {
    return this.svc.submissions(societyId, status);
  }

  // ---- Advocate decision at the seminar ----
  @Post('submissions/:id/decision')
  @Roles('ADMIN', 'STAFF')
  decide(
    @Param('id') id: string,
    @Body() body: { decision: 'APPROVED' | 'REJECTED'; note?: string },
    @CurrentUser() user: JwtUser,
  ) {
    return this.svc.decide(id, body.decision, body.note, user.sub);
  }

  // ---- Member-facing: discrepancies for the logged-in owner ----
  @Get('mine')
  @Roles('OWNER', 'COMMITTEE', 'ADMIN', 'STAFF')
  mine(@CurrentUser() user: JwtUser) {
    return this.svc.memberView(user);
  }
}
