import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { MembersService } from './members.service';
import { MembersController } from './members.controller';

@Module({
  imports: [AuthModule],
  controllers: [MembersController],
  providers: [MembersService],
})
export class MembersModule {}
