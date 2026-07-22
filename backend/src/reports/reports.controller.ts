import { Body, Controller, Get, Post, Query, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt.guard';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { ReportsService, ReportFilters } from './reports.service';

@Controller('reports')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('COMMITTEE', 'ADMIN', 'LEGAL')
export class ReportsController {
  constructor(private reports: ReportsService) {}

  @Get('catalog')
  catalog() {
    return this.reports.catalog();
  }

  @Post('query')
  query(@Body() body: { societyId: string } & ReportFilters) {
    const { societyId, ...filters } = body;
    return this.reports.query(societyId, filters);
  }

  @Get('export')
  export(@Query('societyId') societyId: string, @Query() q: any) {
    const { societyId: _omit, ...filters } = q;
    // coerce booleans that arrive as strings
    if (filters.hasCertificate !== undefined) filters.hasCertificate = filters.hasCertificate === 'true';
    if (filters.hasNomination !== undefined) filters.hasNomination = filters.hasNomination === 'true';
    if (filters.docsPending !== undefined) filters.docsPending = filters.docsPending === 'true';
    return this.reports.export(societyId, filters);
  }
}
