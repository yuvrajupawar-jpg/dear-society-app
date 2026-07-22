import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { SocietyService } from './society.service';
import { SocietyController } from './society.controller';

@Module({
  imports: [AuthModule],
  controllers: [SocietyController],
  providers: [SocietyService],
})
export class SocietyModule {}
