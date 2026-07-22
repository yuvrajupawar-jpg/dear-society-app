import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { MeService } from './me.service';
import { MeController } from './me.controller';

@Module({
  imports: [AuthModule], // for JwtModule + JwtAuthGuard
  controllers: [MeController],
  providers: [MeService],
})
export class MeModule {}
