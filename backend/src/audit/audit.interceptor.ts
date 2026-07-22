import { CallHandler, ExecutionContext, Injectable, NestInterceptor } from '@nestjs/common';
import { Observable } from 'rxjs';
import { tap } from 'rxjs/operators';
import { PrismaService } from '../prisma/prisma.service';

/** Writes an AuditLog entry for every mutating request. Never blocks the response. */
@Injectable()
export class AuditInterceptor implements NestInterceptor {
  constructor(private prisma: PrismaService) {}

  intercept(ctx: ExecutionContext, next: CallHandler): Observable<any> {
    const req = ctx.switchToHttp().getRequest();
    const mutating = ['POST', 'PUT', 'PATCH', 'DELETE'].includes(req.method);
    return next.handle().pipe(
      tap(() => {
        if (!mutating) return;
        const entity = String(req.path || req.url).split('/').filter(Boolean)[1] ?? 'unknown';
        this.prisma.auditLog
          .create({
            data: {
              userId: req.user?.sub ?? null,
              action: `${req.method} ${req.path || req.url}`,
              entity,
            },
          })
          .catch(() => undefined);
      }),
    );
  }
}
