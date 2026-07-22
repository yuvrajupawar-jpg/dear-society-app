import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { DiscrepanciesService } from './discrepancies.service';
import { DiscrepanciesController } from './discrepancies.controller';

@Module({
  imports: [AuthModule],
  controllers: [DiscrepanciesController],
  providers: [DiscrepanciesService],
})
export class DiscrepanciesModule {}
