import {
  Controller, Get, Post, Query, UploadedFile, UseGuards, UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { JwtAuthGuard } from '../auth/jwt.guard';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { RosterService } from './roster.service';

@Controller('roster')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('COMMITTEE', 'ADMIN', 'LEGAL')
export class RosterController {
  constructor(private roster: RosterService) {}

  /** POST /api/roster/import?societyId=... (multipart form field: file) */
  @Post('import')
  @UseInterceptors(FileInterceptor('file'))
  import(
    @Query('societyId') societyId: string,
    @UploadedFile() file: Express.Multer.File,
    @Query('uploadedBy') uploadedBy?: string,
  ) {
    return this.roster.import(societyId, file, uploadedBy);
  }

  @Get('imports')
  imports(@Query('societyId') societyId: string) {
    return this.roster.imports(societyId);
  }

  /** Member-vs-non-member roster view for the committee. */
  @Get('members')
  members(@Query('societyId') societyId: string) {
    return this.roster.membersView(societyId);
  }
}
