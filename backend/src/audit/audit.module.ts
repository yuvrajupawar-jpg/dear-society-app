import { Controller, Get, Module, Query, UseGuards } from '@nestjs/common';
import { APP_INTERCEPTOR } from '@nestjs/core';
import { PrismaService } from '../prisma/prisma.service';
import { AuthModule } from '../auth/auth.module';
import { JwtAuthGuard } from '../auth/jwt.guard';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { AuditInterceptor } from './audit.interceptor';

@Controller('audit')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('ADMIN', 'COMMITTEE')
class AuditController {
  constructor(private prisma: PrismaService) {}

  @Get()
  list(@Query('limit') limit = '100') {
    return this.prisma.auditLog.findMany({
      orderBy: { at: 'desc' },
      take: Math.min(Number(limit) || 100, 500),
    });
  }
}

@Module({
  imports: [AuthModule],
  controllers: [AuditController],
  providers: [{ provide: APP_INTERCEPTOR, useClass: AuditInterceptor }],
})
export class AuditModule {}
