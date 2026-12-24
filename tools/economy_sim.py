#!/usr/bin/env python3
"""Monedas por partida rapida (1 jugador, sin VIP ni mejoras) y cuantas partidas cuesta cada articulo.

Uso:  python3 tools/economy_sim.py
Lee los montos, multas, tareas y precios de src/shared/Config.lua, asi no se desfasa del juego.
Las frecuencias y los porcentajes de cada tipo de jugador son SUPUESTOS, no mediciones. Usa valores esperados
(promedios), noche por noche, porque el piso de paga se aplica por noche.
"""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = open(os.path.join(ROOT, "src", "shared", "Config.lua"), encoding="utf8").read()


def block(start):
    """Texto de la tabla que empieza en `start` (hasta su llave de cierre al inicio de linea)."""
    i = SRC.index(start)
    return SRC[i:SRC.index("\n}", i)]


REWARDS = {k: float(v) for k, v in re.findall(r"^\t(\w+) = (-?[\d.]+),", block("Config.Rewards = {"), re.M)}
FINES = {k: [int(x) for x in v.split(",")] for k, v in re.findall(r"(\w+) = \{([\d, ]+)\}", block("Config.Fines = {"))}
CHORES = [int(x) for x in re.findall(r"Coins = (\d+)", block("Config.Chores = {"))]
DOUBLE = [float(x) for x in re.findall(r"DoubleOrder = ([\d.]+)", block("Config.Nights = {"))]
ITEMS = [(n, int(p)) for n, p in re.findall(r'Id = "\w+"[^\n]*?Name = "([^"]+)"[^\n]*?Price = (\d+)', block("Config.Shop = {"))
         if int(p) > 0]
CHORE_AVG = sum(CHORES) / len(CHORES)

# Supuestos por noche (noches 1 a 5), un jugador
REAL = [3.7, 3.8, 3.8, 3.65, 3.45]        # vecinos de verdad
FAKE = [1.6, 2.0, 2.3, 2.65, 2.95]        # Copycats
ANOMALIES = [5.5, 7, 8.5, 10, 11]
TASKS = [3.5, 4, 4.5, 5, 5]

# sales/fake/anom/task = fraccion que resuelve; ignored/false = veces por noche; caught = probabilidad de que lo
# atrapen esa noche; alice = probabilidad de rechazar a la falsa Ms. Alice (noche 5).
# Lo que no vende ni ignora de los vecinos de verdad se cuenta como cortina equivocada; el Copycat que no
# rechaza se cuenta como vendido.
PLAYERS = {
    "mediocre":  dict(sales=0.80, fake=0.65, anom=0.35, task=0.55, ignored=0.5, false=1.0, caught=0.50, alice=0.0),
    "normal":    dict(sales=0.95, fake=0.88, anom=0.60, task=0.80, ignored=0.1, false=0.5, caught=0.20, alice=1.0),
    "excelente": dict(sales=1.00, fake=0.98, anom=0.85, task=0.95, ignored=0.0, false=0.1, caught=0.05, alice=1.0),
}


def night(n, p):
    """(ganado, multas, pago) de la noche n (0 a 4), superada."""
    r = REWARDS
    sold = REAL[n] * p["sales"]
    earned = (sold * (r["GoodSale"] + DOUBLE[n] * r["DoubleSaleBonus"])
              + FAKE[n] * p["fake"] * r["CaughtCopycat"]
              + ANOMALIES[n] * p["anom"] * r["ReportOk"]
              + TASKS[n] * p["task"] * CHORE_AVG
              + r["NightSurvived"]
              + (r["LichaCaught"] * p["alice"] if n == 4 else 0))
    shutter = max(0.0, REAL[n] * (1 - p["sales"]) - p["ignored"])
    fines = (p["false"] * FINES["FalseReport"][n]
             + shutter * FINES["WrongShutter"][n]
             + p["ignored"] * FINES["IgnoredNeighbor"][n]
             + FAKE[n] * (1 - p["fake"]) * FINES["CopycatSold"][n]
             + p["caught"] * FINES["Caught"][n])
    return earned, fines, max(earned - fines, r["NightFloor"])


def main():
    totals = {}
    print("Partida rapida, 1 jugador, sin multiplicadores")
    print("%-10s %8s %8s %8s   %s" % ("jugador", "ganado", "multas", "cobra", "paga por noche"))
    for name, p in PLAYERS.items():
        nights = [night(n, p) for n in range(5)]
        totals[name] = sum(x[2] for x in nights)
        print("%-10s %8.0f %8.0f %8.0f   %s" % (name, sum(x[0] for x in nights), sum(x[1] for x in nights),
                                               totals[name], " / ".join("%.0f" % x[2] for x in nights)))
    print("\n%-24s %6s   %s" % ("articulo (partidas)", "precio", "  ".join("%9s" % n for n in totals)))
    for item, price in sorted(ITEMS, key=lambda x: (x[1], x[0])):
        print("%-24s %6d   %s" % (item[:24], price, "  ".join("%9.1f" % (price / t) for t in totals.values())))


if __name__ == "__main__":
    main()
