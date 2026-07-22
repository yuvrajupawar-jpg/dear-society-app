import { Controller, Get, Param, Query, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt.guard';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { MembersService } from './members.service';

@Controller('members')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('COMMITTEE', 'ADMIN', 'LEGAL')
export class MembersController {
  constructor(private members: MembersService) {}

  @Get('status-summary')
  summary(@Query('societyId') societyId: string) {
    return this.members.statusSummary(societyId);
  }

  @Get()
  list(@Query('societyId') societyId: string) {
    return this.members.list(societyId);
  }

  @Get(':id')
  get(@Param('id') id: string) {
    return this.members.get(id);
  }
}
