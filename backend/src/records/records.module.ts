import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { RecordsService } from './records.service';
import { RecordsController } from './records.controller';

@Module({
  imports: [AuthModule],
  controllers: [RecordsController],
  providers: [RecordsService],
})
export class RecordsModule {}
