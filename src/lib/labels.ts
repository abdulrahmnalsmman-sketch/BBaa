import type { SessionStatus } from '@/types';

export const sessionStatusLabels: Record<SessionStatus, string> = {
  scheduled: 'مجدولة',
  open: 'مفتوحة',
  closed: 'مغلقة',
};
