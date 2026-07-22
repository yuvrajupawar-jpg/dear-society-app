import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { BannersService } from './banners.service';
import { ContentController } from './content.controller';

@Module({
  imports: [AuthModule],
  controllers: [ContentController],
  providers: [BannersService],
})
export class ContentModule {}
