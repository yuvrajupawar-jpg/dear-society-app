import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { APP_GUARD } from '@nestjs/core';
import { ThrottlerModule, ThrottlerGuard } from '@nestjs/throttler';
import { PrismaModule } from './prisma/prisma.module';
import { AuthModule } from './auth/auth.module';
import { MembersModule } from './members/members.module';
import { SocietyModule } from './society/society.module';
import { RosterModule } from './roster/roster.module';
import { MeModule } from './me/me.module';
import { CasesModule } from './cases/cases.module';
import { RecordsModule } from './records/records.module';
import { ReportsModule } from './reports/reports.module';
import { NotificationsModule } from './notifications/notifications.module';
import { AuditModule } from './audit/audit.module';
import { ContentModule } from './content/content.module';
import { ChecklistModule } from './checklist/checklist.module';
import { OcrModule } from './ocr/ocr.module';
import { DiscrepanciesModule } from './discrepancies/discrepancies.module';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true }),
    ThrottlerModule.forRoot([{ ttl: 60000, limit: 120 }]), // 120 req/min/IP default
    PrismaModule,
    NotificationsModule,
    OcrModule,
    AuthModule,
    MembersModule,
    SocietyModule,
    RosterModule,
    MeModule,
    CasesModule,
    RecordsModule,
    ReportsModule,
    ContentModule,
    ChecklistModule,
    DiscrepanciesModule,
    AuditModule,
  ],
  providers: [{ provide: APP_GUARD, useClass: ThrottlerGuard }],
})
export class AppModule {}
