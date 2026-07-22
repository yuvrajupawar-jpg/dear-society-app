import {
  BadRequestException, Body, Controller, Get, Param, Post,
  UploadedFile, UseGuards, UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { IsNumber, IsOptional, IsString, Min } from 'class-validator';

// Members may upload a single PDF, max 1 MB.
const MAX_UPLOAD_BYTES = 1024 * 1024;
const PDF_UPLOAD_OPTIONS = {
  limits: { fileSize: MAX_UPLOAD_BYTES },
  fileFilter: (_req: any, file: any, cb: any) => {
    const isPdf =
      file.mimetype === 'application/pdf' ||
      /\.pdf$/i.test(file.originalname || '');
    if (!isPdf) return cb(new BadRequestException('Only PDF files are allowed'), false);
    cb(null, true);
  },
};
import { JwtAuthGuard, JwtUser } from '../auth/jwt.guard';
import { CurrentUser } from '../auth/current-user.decorator';
import { MeService } from './me.service';

class GenerateApplicationDto {
  @IsOptional() @IsString() occupation?: string;
  @IsOptional() @IsString() address?: string;
  @IsOptional() @IsNumber() @Min(5) shares?: number;
}

class UploadDto {
  @IsString() docType!: string;
}

class NominationDto {
  @IsString() nomineeName!: string;
  @IsOptional() @IsString() relationship?: string;
  @IsOptional() @IsNumber() proportion?: number;
}

@Controller('me')
@UseGuards(JwtAuthGuard)
export class MeController {
  constructor(private me: MeService) {}

  @Get()
  context(@CurrentUser() user: JwtUser) {
    return this.me.me(user);
  }

  @Post('declare')
  declare(@CurrentUser() user: JwtUser, @Body() body: { reason: string }) {
    return this.me.declare(user, body.reason);
  }

  @Post('documents')
  @UseInterceptors(FileInterceptor('file', PDF_UPLOAD_OPTIONS))
  upload(
    @CurrentUser() user: JwtUser,
    @UploadedFile() file: Express.Multer.File,
    @Body() dto: UploadDto,
  ) {
    if (!file) throw new BadRequestException('No file (PDF, max 1 MB) uploaded');
    if (file.size > MAX_UPLOAD_BYTES) throw new BadRequestException('File exceeds the 1 MB limit');
    if (file.mimetype !== 'application/pdf' && !/\.pdf$/i.test(file.originalname || '')) {
      throw new BadRequestException('Only PDF files are allowed');
    }
    return this.me.uploadDocument(user, file, dto.docType);
  }

  @Post('documents/:id/ocr')
  ocr(@Param('id') id: string) {
    return this.me.ocr(id);
  }

  @Post('application:generate')
  generate(@CurrentUser() user: JwtUser, @Body() dto: GenerateApplicationDto) {
    return this.me.generateApplication(user, dto);
  }

  @Post('nomination')
  addNomination(@CurrentUser() user: JwtUser, @Body() dto: NominationDto) {
    return this.me.addNomination(user, dto);
  }

  @Post('nomination:generate')
  generateNomination(@CurrentUser() user: JwtUser) {
    return this.me.generateNomination(user);
  }
}
