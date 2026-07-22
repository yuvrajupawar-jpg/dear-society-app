import {
  BadRequestException, Body, Controller, Delete, Get, Param, Patch, Post,
  UploadedFile, UseGuards, UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { IsBoolean, IsOptional, IsString, IsInt } from 'class-validator';
import { JwtAuthGuard } from '../auth/jwt.guard';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { BannersService } from './banners.service';

// Banner images: committee/admin only. jpg/png/webp/gif, max 3 MB.
const MAX_IMAGE_BYTES = 3 * 1024 * 1024;
const IMAGE_UPLOAD_OPTIONS = {
  limits: { fileSize: MAX_IMAGE_BYTES },
  fileFilter: (_req: any, file: any, cb: any) => {
    const ok =
      /^image\/(jpe?g|png|webp|gif)$/i.test(file.mimetype) ||
      /\.(jpe?g|png|webp|gif)$/i.test(file.originalname || '');
    if (!ok) return cb(new BadRequestException('Only image files (jpg, png, webp, gif) are allowed'), false);
    cb(null, true);
  },
};

class BannerDto {
  @IsString() imageUri!: string;
  @IsOptional() @IsString() title?: string;
  @IsOptional() @IsString() linkTarget?: string;
  @IsOptional() @IsInt() sortOrder?: number;
  @IsOptional() @IsBoolean() active?: boolean;
}
class ReorderDto { @IsString({ each: true }) ids!: string[]; }

@Controller()
export class ContentController {
  constructor(private banners: BannersService) {}

  // ---- public ----
  @Get('content/home')
  home() {
    return this.banners.homeContent();
  }

  @Get('banners')
  active() {
    return this.banners.active();
  }

  // ---- admin ----
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN', 'COMMITTEE')
  @Get('banners/all')
  all() {
    return this.banners.all();
  }

  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN', 'COMMITTEE')
  @Post('banners/upload')
  @UseInterceptors(FileInterceptor('file', IMAGE_UPLOAD_OPTIONS))
  uploadImage(@UploadedFile() file: Express.Multer.File) {
    if (!file) throw new BadRequestException('No image uploaded (jpg/png/webp, max 3 MB)');
    if (file.size > MAX_IMAGE_BYTES) throw new BadRequestException('Image exceeds the 3 MB limit');
    return this.banners.saveImage(file);
  }

  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN', 'COMMITTEE')
  @Post('banners')
  create(@Body() dto: BannerDto) {
    return this.banners.create(dto);
  }

  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN', 'COMMITTEE')
  @Patch('banners/:id')
  update(@Param('id') id: string, @Body() dto: Partial<BannerDto>) {
    return this.banners.update(id, dto);
  }

  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN', 'COMMITTEE')
  @Delete('banners/:id')
  remove(@Param('id') id: string) {
    return this.banners.remove(id);
  }

  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN', 'COMMITTEE')
  @Post('banners/reorder')
  reorder(@Body() dto: ReorderDto) {
    return this.banners.reorder(dto.ids);
  }
}
