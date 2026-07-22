import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { RosterService } from './roster.service';
import { RosterController } from './roster.controller';

@Module({
  imports: [AuthModule],
  controllers: [RosterController],
  providers: [RosterService],
})
export class RosterModule {}
