import { describe, expect, it } from "vitest";
import { starsFor, xpFor } from "../src/progress/scoring.js";
import { effectiveStreak, localDate, nextStreak } from "../src/progress/streak.js";

describe("starsFor", () => {
  it("limiares", () => {
    expect(starsFor(5, 5)).toBe(3);
    expect(starsFor(4, 5)).toBe(2);
    expect(starsFor(3, 5)).toBe(1);
    expect(starsFor(2, 5)).toBe(0);
    expect(starsFor(0, 0)).toBe(0);
  });
  it("bordas com outros totais", () => {
    expect(starsFor(4, 6)).toBe(1); // 66%
    expect(starsFor(5, 6)).toBe(2); // 83%
    expect(starsFor(6, 6)).toBe(3);
    expect(starsFor(0, 5)).toBe(0);
    expect(starsFor(8, 10)).toBe(2); // exatamente 80%
    expect(starsFor(6, 10)).toBe(1); // exatamente 60%
  });
});

describe("xpFor", () => {
  it("primeira conclusão, repetição e zero estrelas", () => {
    expect(xpFor(5, 3, true)).toBe(65);
    expect(xpFor(5, 3, false)).toBe(13);
    expect(xpFor(2, 0, true)).toBe(0);
    expect(xpFor(2, 0, false)).toBe(0);
  });
  it("arredonda para baixo nas repetições", () => {
    expect(xpFor(3, 1, false)).toBe(7); // floor(35/5)
    expect(xpFor(4, 2, false)).toBe(10); // floor(50/5)
  });
});

describe("localDate", () => {
  const t = new Date("2026-12-23T02:30:00Z");
  it("aplica o fuso do aluno", () => {
    expect(localDate(t, -180)).toBe("2026-12-22");
    expect(localDate(t, 0)).toBe("2026-12-23");
    expect(localDate(t, 840)).toBe("2026-12-23");
  });
  it("virada de ano", () => {
    expect(localDate(new Date("2026-12-31T23:30:00Z"), 120)).toBe("2027-01-01");
    expect(localDate(new Date("2027-01-01T00:10:00Z"), -180)).toBe("2026-12-31");
  });
  it("23h50 e 00h10 locais caem em dias diferentes mesmo em UTC consecutivo", () => {
    // aluno em UTC-3: 23h50 locais = 02h50Z, 00h10 locais = 03h10Z (dia seguinte local)
    expect(localDate(new Date("2026-12-23T02:50:00Z"), -180)).toBe("2026-12-22");
    expect(localDate(new Date("2026-12-23T03:10:00Z"), -180)).toBe("2026-12-23");
  });
});

describe("nextStreak", () => {
  it("casos do contrato", () => {
    expect(nextStreak(null, "2026-12-23", 0)).toBe(1);
    expect(nextStreak("2026-12-23", "2026-12-23", 4)).toBe(4);
    expect(nextStreak("2026-12-22", "2026-12-23", 4)).toBe(5);
    expect(nextStreak("2026-12-20", "2026-12-23", 4)).toBe(1);
  });
  it("virada de mês e de ano; ano bissexto", () => {
    expect(nextStreak("2026-12-31", "2027-01-01", 2)).toBe(3);
    expect(nextStreak("2026-01-31", "2026-02-01", 2)).toBe(3);
    expect(nextStreak("2028-02-28", "2028-02-29", 2)).toBe(3);
    expect(nextStreak("2028-02-29", "2028-03-01", 2)).toBe(3);
    expect(nextStreak("2026-02-28", "2026-03-01", 2)).toBe(3);
  });
  it("última atividade no futuro (mudou de fuso) não zera a sequência", () => {
    expect(nextStreak("2026-12-24", "2026-12-23", 4)).toBe(4);
  });
});

describe("effectiveStreak", () => {
  it("hoje e ontem mantêm; 2 dias atrás e null zeram; futuro mantém", () => {
    expect(effectiveStreak("2026-12-23", "2026-12-23", 4)).toBe(4);
    expect(effectiveStreak("2026-12-22", "2026-12-23", 4)).toBe(4);
    expect(effectiveStreak("2026-12-21", "2026-12-23", 4)).toBe(0);
    expect(effectiveStreak(null, "2026-12-23", 4)).toBe(0);
    expect(effectiveStreak("2026-12-24", "2026-12-23", 4)).toBe(4);
  });
});
