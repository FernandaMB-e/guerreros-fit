import { Component, inject, OnInit, signal, computed } from '@angular/core';
import { CommonModule } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { ScheduleBrief, ScheduleDetail } from '../../core/models/models';
import { Avatar } from '../../shared/avatar';
import { membershipTag } from '../../core/utils/format';

interface ScheduleItem extends ScheduleBrief {
  is_active: boolean;
  student_count: number;
}

@Component({
  selector: 'app-schedules',
  standalone: true,
  imports: [CommonModule, Avatar],
  templateUrl: './schedules.html',
  styleUrl: './schedules.css',
})
export class Schedules implements OnInit {
  private http = inject(HttpClient);

  schedules = signal<ScheduleItem[]>([]);
  selectedSchedule = signal<ScheduleDetail | null>(null);

  weekDays = [
    { id: 0, label: 'LUN' },
    { id: 1, label: 'MAR' },
    { id: 2, label: 'MIÉ' },
    { id: 3, label: 'JUE' },
    { id: 4, label: 'VIE' },
  ];

  hoursList = ['06:00', '07:00', '08:00', '16:00', '17:00', '18:00', '19:00'];

  hours = computed(() => {
    const custom = this.schedules().map((s) => s.start_time.substring(0, 5));
    return Array.from(new Set([...this.hoursList, ...custom])).sort();
  });

  ngOnInit() {
    this.loadSchedules();
  }

  loadSchedules() {
    this.http.get<ScheduleItem[]>('/api/schedules').subscribe({
      next: (data) => {
        this.schedules.set(data);

        if (data.length > 0) {
          const activeId = this.selectedSchedule()?.id;
          const exists = data.some((s) => s.id === activeId);

          this.selectSchedule(exists ? activeId! : data[0].id);
        } else {
          this.selectedSchedule.set(null);
        }
      },
    });
  }

  selectSchedule(id: number) {
    this.http.get<ScheduleDetail>(`/api/schedules/${id}`).subscribe({
      next: (detail) => this.selectedSchedule.set(detail),
    });
  }

  getScheduleForSlot(hourStr: string, dayIndex: number): ScheduleItem | undefined {
    return this.schedules().find((s) => {
      const start = s.start_time.substring(0, 5);
      return start === hourStr && s.weekdays.includes(dayIndex);
    });
  }

  formatTime(timeStr: string): string {
    return timeStr ? timeStr.substring(0, 5) : '';
  }

  getStudentStatusLabel(client: any): { text: string; css: string } {
    if (!client.membership) {
      return { text: 'Sin suscripción', css: 'tag-gray' };
    }

    const { label, css } = membershipTag(client.membership.status);

    if (
      client.membership.status === 'por_vencer' &&
      client.membership.days_left !== null
    ) {
      const d = client.membership.days_left;
      const text =
        d === 0 ? 'Vence hoy' : d === 1 ? 'Vence en 1 día' : `Vence en ${d} días`;

      return { text, css };
    }

    return { text: label, css };
  }
}