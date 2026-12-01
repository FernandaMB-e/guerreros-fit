import { HttpClient } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { from, switchMap } from 'rxjs';
import { Client, Plan, Proof, ProofCounts, ProofStatus } from '../../core/models/models';

@Injectable({ providedIn: 'root' })
export class ProofsApi {
  private http = inject(HttpClient);

  list(status: ProofStatus) {
    return this.http.get<Proof[]>('/api/proofs', { params: { status } });
  }

  counts() {
    return this.http.get<ProofCounts>('/api/proofs/summary');
  }

  plans() {
    return this.http.get<Plan[]>('/api/plans');
  }

  createPlan(name: string, duration_days: number) {
    return this.http.post<Plan>('/api/plans', { name, duration_days, price: 0, is_active: true });
  }

  clients(q: string) {
    return this.http.get<Client[]>('/api/clients', { params: { q, limit: 5 } });
  }

  /** Subida manual: el comprobante queda pendiente, sin cliente ni plan. */
  upload(file: File) {
    const body = new FormData();
    body.append('file', file);
    return this.http.post<Proof>('/api/proofs', body);
  }

  /** Genera un ticket en imagen para pagos en efectivo y lo sube al endpoint actual. */
  uploadCashReceipt() {
    return from(this.buildCashTicketFile()).pipe(switchMap((file) => this.upload(file)));
  }

  approve(id: number, body: { client_id: number; plan_id: number }) {
    return this.http.post<Proof>(`/api/proofs/${id}/approve`, body);
  }

  reject(id: number, reason: string | null) {
    return this.http.post<Proof>(`/api/proofs/${id}/reject`, { reason });
  }

  private buildCashTicketFile(): Promise<File> {
    return new Promise((resolve) => {
      const canvas = document.createElement('canvas');
      canvas.width = 720;
      canvas.height = 420;
      const ctx = canvas.getContext('2d')!;

      ctx.fillStyle = '#FFFDF7';
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      ctx.strokeStyle = '#F5B700';
      ctx.lineWidth = 10;
      ctx.strokeRect(20, 20, canvas.width - 40, canvas.height - 40);

      ctx.fillStyle = '#F5B700';
      ctx.fillRect(235, 65, 250, 44);
      ctx.fillStyle = '#111111';
      ctx.font = 'bold 20px sans-serif';
      ctx.textAlign = 'center';
      ctx.fillText('GUERREROS FIT', 360, 94);

      ctx.fillStyle = '#111111';
      ctx.font = 'bold 40px sans-serif';
      ctx.fillText('PAGO EN EFECTIVO', 360, 185);

      ctx.fillStyle = '#555555';
      ctx.font = '24px sans-serif';
      ctx.fillText('Registrado en recepción', 360, 235);
      ctx.fillText('No requiere imagen de comprobante', 360, 272);

      const fecha = new Date().toLocaleDateString('es-MX', {
        day: '2-digit',
        month: 'short',
        year: 'numeric',
      });
      ctx.fillStyle = '#7A756D';
      ctx.font = '20px sans-serif';
      ctx.fillText(`Fecha: ${fecha}`, 360, 340);

      canvas.toBlob(
        (blob) => resolve(new File([blob!], 'pago-efectivo.jpg', { type: 'image/jpeg' })),
        'image/jpeg',
        0.9,
      );
    });
  }
}