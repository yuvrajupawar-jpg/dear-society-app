import { Body, Controller, Delete, Get, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { IsBoolean, IsIn, IsInt, IsOptional, IsString } from 'class-validator';
import { JwtAuthGuard } from '../auth/jwt.guard';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { ChecklistService } from './checklist.service';

class ItemDto {
  @IsString() label!: string;
  @IsOptional() @IsIn(['DATE', 'TEXT', 'DOCUMENT']) answerType?: string;
  @IsOptional() @IsBoolean() required?: boolean;
  @IsOptional() @IsString() helpText?: string;
  @IsOptional() @IsString() appliesTo?: string;
  @IsOptional() @IsInt() sortOrder?: number;
}
class ResponseDto {
  @IsString() membershipId!: string;
  @IsOptional() @IsString() answerText?: string;
  @IsOptional() @IsString() answerDate?: string;
  @IsOptional() @IsString() proofUri?: string;
  @IsOptional() @IsIn(['PENDING', 'PROVIDED', 'NA']) status?: string;
}

@Controller('checklist')
export class ChecklistController {
  constructor(private checklist: ChecklistService) {}

  @Get()
  items() {
    return this.checklist.items();
  }

  // ---- config (legal team / admin) ----
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('LEGAL', 'ADMIN', 'COMMITTEE')
  @Post()
  create(@Body() dto: ItemDto) {
    return this.checklist.createItem(dto);
  }

  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('LEGAL', 'ADMIN', 'COMMITTEE')
  @Patch(':id')
  update(@Param('id') id: string, @Body() dto: Partial<ItemDto>) {
    return this.checklist.updateItem(id, dto);
  }

  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('LEGAL', 'ADMIN', 'COMMITTEE')
  @Delete(':id')
  remove(@Param('id') id: string) {
    return this.checklist.removeItem(id);
  }

  // ---- responses ----
  @Post(':id/response')
  respond(@Param('id') id: string, @Body() dto: ResponseDto) {
    return this.checklist.respond(id, dto);
  }

  @Get('responses')
  responses(@Query('membershipId') membershipId: string) {
    return this.checklist.responses(membershipId);
  }
}
