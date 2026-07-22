import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { CasesService } from './cases.service';
import { CasesController } from './cases.controller';

@Module({
  imports: [AuthModule],
  controllers: [CasesController],
  providers: [CasesService],
})
export class CasesModule {}
