export class QueueTimeoutError extends Error {
  constructor() {
    super("outbound queue wait exceeded");
    this.name = "QueueTimeoutError";
  }
}

export interface QueueOptions {
  /** Intervalo mínimo entre o início de duas tarefas. */
  minIntervalMs?: number;
  /** Quem esperar mais que isso desiste sem ser executado. */
  maxWaitMs?: number;
}

/** Executa uma tarefa por vez, espaçando os inícios (gentileza com APIs públicas). */
export class OutboundQueue {
  private readonly minIntervalMs: number;
  private readonly maxWaitMs: number;
  private readonly waiting: (() => Promise<void>)[] = [];
  private busy = false;
  private lastStart = -Infinity;

  constructor(opts: QueueOptions = {}) {
    this.minIntervalMs = opts.minIntervalMs ?? 250;
    this.maxWaitMs = opts.maxWaitMs ?? 8000;
  }

  run<T>(task: () => Promise<T>): Promise<T> {
    return new Promise<T>((resolve, reject) => {
      const job = async (): Promise<void> => {
        clearTimeout(timer);
        await task().then(resolve, reject);
      };
      const timer = setTimeout(() => {
        const i = this.waiting.indexOf(job);
        if (i < 0) return;
        this.waiting.splice(i, 1);
        reject(new QueueTimeoutError());
      }, this.maxWaitMs);
      this.waiting.push(job);
      void this.drain();
    });
  }

  private async drain(): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    while (this.waiting.length > 0) {
      const gap = this.lastStart + this.minIntervalMs - Date.now();
      if (gap > 0) await new Promise((r) => setTimeout(r, gap));
      const job = this.waiting.shift(); // pode ter desistido durante o intervalo
      if (!job) break;
      this.lastStart = Date.now();
      await job();
    }
    this.busy = false;
  }
}
