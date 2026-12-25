#!/usr/bin/env python3
"""Monte-Carlo balance simulator for OATHFALL (mirrors the Godot rules).
Run: python3 tools/balance_sim.py [runs]
"""
import random, sys, os, math, copy, statistics
from collections import Counter

COLS, ROWS = 7, 6
EMPTY, P, E = 0, 1, 2

# ---------------------------------------------------------------- data
HEROES = {
    "knight": dict(name="Knight", hp=66, oath=8, aether=4, abilities=["shield_bash", "lay_on_hands", "iron_vow"]),
    "ranger": dict(name="Ranger", hp=56, oath=10, aether=4, abilities=["pinning_shot", "hunters_mark", "volley"]),
    "sorcerer": dict(name="Sorcerer", hp=48, oath=7, aether=4, abilities=["arcane_bolt", "siphon_flame", "pyre_of_judgement"]),
}

ENEMIES = {
    "goblin": dict(name="Grikk", hp=44, oath_dmg=7, oath_block=0, oath_heal=0, oath_poison=0, oath_weak=0,
                   special_name="Throw Dirt", every=3, special=dict(dmg=4, weak=2), depth=1, gold=17, xp=34),
    "ghoul": dict(name="Marrow-Eater", hp=50, oath_dmg=7, oath_block=0, oath_heal=3, oath_poison=0, oath_weak=0,
                  special_name="Rend Flesh", every=3, special=dict(dmg=4, poison=2), depth=1, gold=17, xp=34),
    "orc": dict(name="Grulnak", hp=76, oath_dmg=9, oath_block=4, oath_heal=0, oath_poison=0, oath_weak=0,
                special_name="War Cry", every=3, special=dict(dmg=4, block=7), depth=2, gold=50, xp=70),
    "cultist": dict(name="Sister Mordra", hp=66, oath_dmg=6, oath_block=0, oath_heal=0, oath_poison=1, oath_weak=0,
                    special_name="Fever Flask", every=3, special=dict(dmg=3, poison=3), depth=2, gold=28, xp=48),
    "barrow": dict(name="Barrow Knight", hp=78, oath_dmg=8, oath_block=6, oath_heal=0, oath_poison=0, oath_weak=0,
                   special_name="Grave Grip", every=3, special=dict(dmg=5, block=8), depth=2, gold=28, xp=48),
    "ogre": dict(name="Bolg", hp=108, oath_dmg=9, oath_block=0, oath_heal=2, oath_poison=0, oath_weak=0,
                 special_name="Bile Spray", every=3, special=dict(dmg=5, poison=3), depth=2, gold=68, xp=95),
    "adept": dict(name="Cinder-Adept Vey", hp=84, oath_dmg=8, oath_block=0, oath_heal=0, oath_poison=1, oath_weak=0,
                  special_name="Immolate", every=2, special=dict(dmg=5, poison=2), depth=2, gold=36, xp=62),
    "blackguard": dict(name="The Blackguard", hp=96, oath_dmg=9, oath_block=6, oath_heal=0, oath_poison=0, oath_weak=0,
                       special_name="Dread Decree", every=3, special=dict(dmg=4, block=6, weak=2), depth=2, gold=38, xp=66),
    "hollowking": dict(name="Malrec", hp=136, oath_dmg=10, oath_block=4, oath_heal=2, oath_poison=0, oath_weak=0,
                       special_name="Soul Harvest", every=3, special=dict(dmg=7, heal=8, weak=2), depth=2, gold=0, xp=150),
}

RELICS = {
    "ember_sigil": ("common", 44, 1.0), "aegis_shard": ("common", 44, 1.0), "thorned_gauntlet": ("common", 42, 1.0),
    "gilded_idol": ("common", 46, 1.0), "raven_feather": ("rare", 60, 1.0), "blighted_chalice": ("rare", 58, 1.0),
    "oathkeepers_seal": ("rare", 66, 1.0), "hunters_ledger": ("rare", 56, 1.0), "witchfire_wick": ("rare", 58, 1.0),
    "executioners_hood": ("rare", 62, 1.0), "twin_fangs": ("epic", 78, 1.0), "iron_rose": ("epic", 80, 1.0),
    "saints_ashes": ("epic", 74, 1.0),
}
RARITY_W = {"common": 5.0, "rare": 3.0, "epic": 1.4}
RELIC_PRIORITY = {
    "knight": ["aegis_shard", "twin_fangs", "blighted_chalice", "ember_sigil", "oathkeepers_seal", "raven_feather",
               "iron_rose", "witchfire_wick", "executioners_hood", "hunters_ledger", "saints_ashes", "gilded_idol", "thorned_gauntlet"],
    "ranger": ["twin_fangs", "hunters_ledger", "ember_sigil", "oathkeepers_seal", "raven_feather", "executioners_hood",
               "iron_rose", "blighted_chalice", "aegis_shard", "saints_ashes", "witchfire_wick", "gilded_idol", "thorned_gauntlet"],
    "sorcerer": ["witchfire_wick", "oathkeepers_seal", "twin_fangs", "hunters_ledger", "ember_sigil", "raven_feather",
                 "iron_rose", "blighted_chalice", "aegis_shard", "executioners_hood", "saints_ashes", "gilded_idol", "thorned_gauntlet"],
}
TEMPLE = {"knight": 1.2, "ranger": 1.1, "sorcerer": 1.15}  # unused placeholder

# ---------------------------------------------------------------- board logic
class Board:
    __slots__ = ("g",)

    def __init__(self):
        self.g = [[0] * COLS for _ in range(ROWS)]

    def clone(self):
        b = Board.__new__(Board)
        b.g = [row[:] for row in self.g]
        return b

    def can_drop(self, c):
        return self.g[0][c] == 0

    def landing(self, c):
        for r in range(ROWS - 1, -1, -1):
            if self.g[r][c] == 0:
                return r
        return -1

    def place(self, c, owner):
        r = self.landing(c)
        if r >= 0:
            self.g[r][c] = owner
        return r

    def is_full(self):
        return all(self.g[0][c] != 0 for c in range(COLS))

    def find_lines(self):
        runs = []
        for dr, dc in ((0, 1), (1, 0), (1, 1), (1, -1)):
            for r in range(ROWS):
                for c in range(COLS):
                    o = self.g[r][c]
                    if o == 0:
                        continue
                    pr, pc = r - dr, c - dc
                    if 0 <= pr < ROWS and 0 <= pc < COLS and self.g[pr][pc] == o:
                        continue
                    cells = []
                    rr, cc = r, c
                    while 0 <= rr < ROWS and 0 <= cc < COLS and self.g[rr][cc] == o:
                        cells.append((cc, rr))
                        rr += dr
                        cc += dc
                    if len(cells) >= 4:
                        runs.append((o, cells, len(cells) - 3))
        return runs

    def resolve_all(self):
        p = e = 0
        while True:
            runs = self.find_lines()
            if not runs:
                break
            cells = set()
            for o, cs, trig in runs:
                if o == P:
                    p += trig
                else:
                    e += trig
                cells.update(cs)
            for c, r in cells:
                self.g[r][c] = 0
            self.gravity()
        return p, e

    def gravity(self):
        for c in range(COLS):
            w = ROWS - 1
            for r in range(ROWS - 1, -1, -1):
                if self.g[r][c] != 0:
                    self.g[w][c] = self.g[r][c]
                    if w != r:
                        self.g[r][c] = 0
                    w -= 1

    def winning_moves(self, owner):
        out = []
        for c in range(COLS):
            r = self.landing(c)
            if r < 0:
                continue
            self.g[r][c] = owner
            if self._has_line(r, c, owner):
                out.append(c)
            self.g[r][c] = 0
        return out

    def _has_line(self, r, c, owner):
        for dr, dc in ((0, 1), (1, 0), (1, 1), (1, -1)):
            n = 1
            rr, cc = r + dr, c + dc
            while 0 <= rr < ROWS and 0 <= cc < COLS and self.g[rr][cc] == owner:
                n += 1; rr += dr; cc += dc
            rr, cc = r - dr, c - dc
            while 0 <= rr < ROWS and 0 <= cc < COLS and self.g[rr][cc] == owner:
                n += 1; rr -= dr; cc -= dc
            if n >= 4:
                return True
        return False

    def window_heuristic(self, owner):
        opp = E if owner == P else P
        total = 0.0
        for dr, dc in ((0, 1), (1, 0), (1, 1), (1, -1)):
            for r in range(ROWS):
                for c in range(COLS):
                    er, ec = r + dr * 3, c + dc * 3
                    if not (0 <= er < ROWS and 0 <= ec < COLS):
                        continue
                    mine = 0; ok = True
                    for i in range(4):
                        v = self.g[r + dr * i][c + dc * i]
                        if v == owner:
                            mine += 1
                        elif v == opp:
                            ok = False; break
                    if not ok:
                        continue
                    if mine == 3: total += 14.0
                    elif mine == 2: total += 2.6
                    elif mine == 1: total += 0.35
        return total

    def center_score(self, owner):
        w = (0.0, 0.5, 1.4, 3.0, 1.4, 0.5, 0.0)
        return sum(w[c] for c in range(COLS) for r in range(ROWS) if self.g[r][c] == owner)

    def evaluate(self, owner):
        opp = E if owner == P else P
        return (len(self.winning_moves(owner)) * 26.0 - len(self.winning_moves(opp)) * 34.0
                + self.window_heuristic(owner) - 1.12 * self.window_heuristic(opp)
                + self.center_score(owner) - 1.05 * self.center_score(opp))


WIN_V, LOSS_V = 160.0, 165.0
INF = 1e18


def search_ai(b, depth, turn, maximizing_owner, alpha, beta):
    """Value from maximizing_owner's perspective."""
    if depth <= 0:
        return b.evaluate(maximizing_owner)
    moves = [c for c in range(COLS) if b.can_drop(c)]
    if not moves:
        return b.evaluate(maximizing_owner)
    other = E if maximizing_owner == P else P
    if turn == maximizing_owner:
        best = -INF
        for c in moves:
            ch = b.clone(); ch.place(c, turn); pt, et = ch.resolve_all()
            gain = (et * WIN_V - pt * LOSS_V) if maximizing_owner == E else (pt * WIN_V - et * LOSS_V)
            val = gain + (search_ai(ch, depth - 1, other, maximizing_owner, alpha, beta) if depth > 1 else ch.evaluate(maximizing_owner))
            if val > best: best = val
            if val > alpha: alpha = val
            if alpha >= beta: break
        return best
    else:
        best = INF
        for c in moves:
            ch = b.clone(); ch.place(c, turn); pt, et = ch.resolve_all()
            gain = (et * WIN_V - pt * LOSS_V) if maximizing_owner == E else (pt * WIN_V - et * LOSS_V)
            val = gain + (search_ai(ch, depth - 1, maximizing_owner, maximizing_owner, alpha, beta) if depth > 1 else ch.evaluate(maximizing_owner))
            if val < best: best = val
            if val < beta: beta = val
            if alpha >= beta: break
        return best


def choose_move(state, owner, depth, rng=None):
    moves = [c for c in range(COLS) if state.can_drop(c)]
    if not moves:
        return -1
    opp = E if owner == P else P
    own_w = state.winning_moves(owner)
    opp_w = state.winning_moves(opp)
    if own_w:
        cand = own_w
    elif opp_w:
        cand = opp_w
    else:
        cand = moves
    best_c, best_v = cand[0], -INF
    for c in cand:
        ch = state.clone(); ch.place(c, owner); pt, et = ch.resolve_all()
        gain = (pt * WIN_V - et * LOSS_V) if owner == P else (et * WIN_V - pt * LOSS_V)
        if depth > 1:
            val = gain + search_ai(ch, depth - 1, opp, owner, -INF, INF)
        else:
            val = gain + ch.evaluate(owner)
        if rng:
            val += rng.uniform(-0.6, 0.6)
        if val > best_v:
            best_v, best_c = val, c
    return best_c


# ---------------------------------------------------------------- combat
class Battle:
    def __init__(self, hero_id, enemy_id, st, rng, ai_depth=None):
        self.hero_id = hero_id; self.h = HEROES[hero_id]
        self.eid = enemy_id; self.e = ENEMIES[enemy_id]
        self.st = st  # run state dict
        self.rng = rng
        self.rel = set(st["relics"])
        self.b = Board()
        self.p_hp = st["hp"]; self.p_max = st["max_hp"]; self.p_block = 0; self.p_aether = self.h["aether"]
        self.p_weak = 0; self.p_poison = 0
        self.e_hp = self.e["hp"]; self.e_max = self.e["hp"]; self.e_block = 0
        self.e_vuln = 2 if "hunters_ledger" in self.rel else 0
        self.e_weak = 0; self.e_poison = 0
        self.special_in = self.e["every"]
        self.next_oath_bonus = 0; self.next_oath_extra = 0
        self.first_oath_done = False; self.iron_rose_used = False
        self.potion_used = False
        self.ai_depth = ai_depth if ai_depth is not None else 2
        self.stats = dict(turns=0, p_oaths=0)
        self.done = False; self.win = False

    # --- damage helpers
    def deal_to_enemy(self, base, ignore_block=False):
        mult = 1.0
        if self.p_weak > 0: mult *= 0.75
        if self.e_vuln > 0: mult *= 1.5
        raw = max(0, int(round(base * mult)))
        blocked = 0
        if not ignore_block and self.e_block > 0:
            blocked = min(self.e_block, raw); self.e_block -= blocked
        dealt = raw - blocked
        self.e_hp = max(0, self.e_hp - dealt)
        return dealt, blocked

    def deal_to_player(self, base, pierce=False):
        mult = 0.75 if self.e_weak > 0 else 1.0
        raw = max(0, int(round(base * mult)))
        blocked = 0
        if not pierce and self.p_block > 0:
            blocked = min(self.p_block, raw); self.p_block -= blocked
        dealt = raw - blocked
        self.p_hp = max(0, self.p_hp - dealt)
        if self.p_hp <= 0 and "iron_rose" in self.rel and not self.iron_rose_used:
            self.iron_rose_used = True; self.p_hp = 1; self.p_block += 8
        return dealt, blocked

    def heal_player(self, n):
        before = self.p_hp; self.p_hp = min(self.p_max, self.p_hp + n); return self.p_hp - before

    def _cast(self, ab):
        h = self.h; wick = "witchfire_wick" in self.rel
        bonus = (2 if self.hero_id == "sorcerer" else 0) + (2 if wick else 0)
        heal_b = 2 if wick else 0
        if ab == "shield_bash":
            self.deal_to_enemy(6); self.p_block += 8
        elif ab == "lay_on_hands":
            self.heal_player(14 + heal_b)
        elif ab == "iron_vow":
            self.p_block += 12; self.next_oath_bonus += 6
        elif ab == "pinning_shot":
            self.deal_to_enemy(8); self.p_block += 6; self.e_weak = min(6, self.e_weak + 2)
        elif ab == "hunters_mark":
            self.e_vuln = min(8, self.e_vuln + 2)
        elif ab == "volley":
            self.next_oath_extra += 1
        elif ab == "arcane_bolt":
            self.deal_to_enemy(8 + bonus)
        elif ab == "siphon_flame":
            self.deal_to_enemy(4 + bonus); self.heal_player(4 + heal_b)
        elif ab == "pyre_of_judgement":
            self.deal_to_enemy(12 + bonus); self.e_vuln = min(8, self.e_vuln + 2)

    def player_casts(self):
        guard = 0
        while guard < 10 and self.e_hp > 0:
            guard += 1
            h = self.hero_id; a = self.p_aether
            choice = None
            if h == "knight":
                if self.p_hp <= self.p_max - 10 and a >= 3 and (a >= 6 or self.p_hp < 0.72 * self.p_max):
                    choice = "lay_on_hands"
                elif a >= 4:
                    choice = "shield_bash"
                elif a == 3 and self.next_oath_bonus == 0:
                    choice = "iron_vow"
                elif a >= 2:
                    choice = "shield_bash"
            elif h == "ranger":
                if self.e_vuln == 0 and a >= 2:
                    choice = "hunters_mark"
                elif self.next_oath_extra == 0 and a >= 4:
                    choice = "volley"
                elif a >= 2:
                    choice = "pinning_shot"
            elif h == "sorcerer":
                if a >= 5 and (self.e_vuln == 0 or a >= 7):
                    choice = "pyre_of_judgement"
                elif self.p_hp <= self.p_max - 5 and a >= 2:
                    choice = "siphon_flame"
                elif a >= 5:
                    choice = "pyre_of_judgement"
                elif a >= 3:
                    choice = "arcane_bolt"
                elif a >= 2:
                    choice = "siphon_flame"
            if choice is None:
                break
            cost = {"shield_bash": 2, "lay_on_hands": 3, "iron_vow": 3, "pinning_shot": 2, "hunters_mark": 2,
                    "volley": 2, "arcane_bolt": 3, "siphon_flame": 2, "pyre_of_judgement": 5}[choice]
            if self.p_aether < cost:
                break
            self.p_aether -= cost
            self._cast(choice)

    def apply_player_oath(self, triggers, chain):
        count = triggers
        if count > 0 and "twin_fangs" in self.rel and not self.first_oath_done:
            self.first_oath_done = True; count += 1
        if count > 0 and self.next_oath_extra > 0:
            count += self.next_oath_extra; self.next_oath_extra = 0
        first = True
        for _ in range(count):
            base = self.st["oath_base"] + self.st.get("oath_bonus", 0)
            if "ember_sigil" in self.rel: base += 2
            if "executioners_hood" in self.rel and self.e_hp <= int(self.e_max * 0.35): base += 3
            if first and self.next_oath_bonus > 0:
                base += self.next_oath_bonus; self.next_oath_bonus = 0
            first = False
            self.deal_to_enemy(base, ignore_block=(self.hero_id == "ranger"))
            self.p_aether = min(10, self.p_aether + 1 + (1 if "raven_feather" in self.rel else 0))
            if self.hero_id == "knight":
                self.p_block += 3
            if "blighted_chalice" in self.rel:
                self.heal_player(2)
            if self.e_hp <= 0:
                break
        self.stats["p_oaths"] += count

    def apply_enemy_oath(self, triggers):
        for _ in range(triggers):
            self.deal_to_player(self.e["oath_dmg"])
            if self.e["oath_block"]:
                self.e_block += self.e["oath_block"]
            if self.e["oath_heal"] and self.e_hp > 0:
                self.e_hp = min(self.e_max, self.e_hp + self.e["oath_heal"])
            if self.e["oath_poison"]:
                self.p_poison += self.e["oath_poison"]
            if self.e["oath_weak"]:
                self.p_weak = min(6, self.p_weak + self.e["oath_weak"])
            if "thorned_gauntlet" in self.rel and self.e_hp > 0:
                self.e_hp = max(0, self.e_hp - 3)
            if self.p_hp <= 0 or self.e_hp <= 0:
                break

    def resolve(self):
        chain = 0
        while not self.done:
            runs = self.b.find_lines()
            if not runs:
                break
            chain += 1
            pt = sum(t for o, _, t in runs if o == P)
            et = sum(t for o, _, t in runs if o == E)
            if pt:
                self.apply_player_oath(pt, chain)
            if self.e_hp > 0 and et:
                self.apply_enemy_oath(et)
            if self.e_hp <= 0:
                self.done = True; self.win = True; return
            if self.p_hp <= 0:
                self.done = True; self.win = False; return
            cells = set()
            for _, cs, _ in runs:
                cells.update(cs)
            for c, r in cells:
                self.b.g[r][c] = 0
            self.b.gravity()
        if self.b.is_full():
            self.b = Board()

    def drink_if_needed(self):
        if not self.potion_used and self.st["potions"] > 0 and self.p_hp <= int(self.p_max * 0.42) and self.p_hp < self.p_max:
            self.st["potions"] -= 1; self.potion_used = True
            self.heal_player(16)

    def player_turn(self):
        self.p_block = 4 if "aegis_shard" in self.rel else 0
        gain = 1 + (1 if "oathkeepers_seal" in self.rel else 0)
        self.p_aether = min(10, self.p_aether + gain)
        if self.p_poison > 0:
            pd = self.p_poison; self.p_poison -= 1
            self.deal_to_player(pd, pierce=True)
            if self.p_hp <= 0:
                self.done = True; self.win = False; return
        self.player_casts()
        if self.e_hp <= 0:
            self.done = True; self.win = True; return
        self.drink_if_needed()
        col = choose_move(self.b, P, 2, self.rng)
        self.stats["turns"] += 1
        self.b.place(col, P)
        self.resolve()
        if self.done:
            return
        if self.p_weak > 0:
            self.p_weak -= 1

    def enemy_turn(self):
        self.potion_used = False
        self.e_block = 0
        if self.e_poison > 0:
            pd = self.e_poison; self.e_poison -= 1
            self.e_hp = max(0, self.e_hp - pd)
            if self.e_hp <= 0:
                self.done = True; self.win = True; return
        self.special_in -= 1
        if self.special_in <= 0:
            self.special_in = self.e["every"]
            sp = self.e["special"]
            if "dmg" in sp:
                self.deal_to_player(sp["dmg"])
            if "block" in sp:
                self.e_block += sp["block"]
            if "heal" in sp:
                self.e_hp = min(self.e_max, self.e_hp + sp["heal"])
            if "weak" in sp:
                self.p_weak = min(6, self.p_weak + sp["weak"])
            if self.p_hp <= 0:
                self.done = True; self.win = False; return
        depth = self.ai_depth if self.ai_depth is not None else 2
        col = choose_move(self.b, E, depth, self.rng)
        if col < 0:
            self.b = Board(); col = 3
        self.b.place(col, E)
        self.resolve()
        if self.done:
            return
        if self.e_vuln > 0:
            self.e_vuln -= 1
        if self.e_weak > 0:
            self.e_weak -= 1

    def run(self, max_turns=32):
        while not self.done and self.stats["turns"] < max_turns:
            self.potion_used = False
            self.player_turn()
            if self.done:
                break
            self.enemy_turn()
        if not self.done:
            self.win = False  # timeout counted as loss
        self.st["hp"] = max(0, self.p_hp)
        return self.win


# ---------------------------------------------------------------- progression
def roll_rewards(unowned, rng):
    picks = []
    pool = list(unowned)
    while len(picks) < 3 and pool:
        weights = [RARITY_W[RELICS[x][0]] for x in pool]
        x = rng.choices(pool, weights=weights, k=1)[0]
        picks.append(x); pool.remove(x)
    return picks


def pick_reward(hero_id, unowned, rng):
    options = roll_rewards(unowned, rng)
    prio = RELIC_PRIORITY[hero_id]
    best = min(options, key=lambda x: prio.index(x))
    return best


def xp_needed(level):
    return 45 + (level - 1) * 40


def simulate_run(hero_id, rng, path, camp_policy="smart", verbose=False):
    h = HEROES[hero_id]
    st = dict(level=1, xp=0, hp=h["hp"], max_hp=h["hp"], oath_base=h["oath"], oath_bonus=0, gold=20, potions=1,
              relics=[], cleared=[], current="start")
    log = []
    nodes = ["goblin" if path[0] == 0 else "ghoul", "orc", "CAMP1",
             "cultist" if path[1] == 0 else "barrow", "ogre", "CAMP2",
             "adept" if path[2] == 0 else "blackguard", "hollowking"]
    for node in nodes:
        if node.startswith("CAMP"):
            # campfire
            rest_amt = math.ceil(st["max_hp"] * 0.35)
            if st["hp"] < st["max_hp"] * 0.68:
                st["hp"] = min(st["max_hp"], st["hp"] + rest_amt)
            elif camp_policy == "smart":
                st["oath_bonus"] += 2
            # shop: 2 random relics, potions, temper
            unowned = [r for r in RELICS if r not in st["relics"]]
            rng.shuffle(unowned)
            stock = unowned[:2]
            prio = RELIC_PRIORITY[hero_id]
            stock.sort(key=lambda x: prio.index(x))
            for rid in stock:
                price = RELICS[rid][1]
                if st["gold"] >= price:
                    st["gold"] -= price
                    st["relics"].append(rid)
                    if rid == "gilded_idol":
                        st["max_hp"] += 5; st["hp"] += 5
            if st["potions"] < 2 and st["gold"] >= 24 and st["hp"] < st["max_hp"]:
                st["gold"] -= 24; st["potions"] += 1
            if st["gold"] >= 40:
                st["gold"] -= 40; st["oath_bonus"] += 1
            log.append(("camp", st["hp"], st["gold"], list(st["relics"])))
            continue
        e = ENEMIES[node]
        b = Battle(hero_id, node, st, rng, ai_depth=e["depth"])
        won = b.run()
        if not won:
            return False, st, log, b.stats, node
        # victory spoils
        gold = e["gold"]
        if "gilded_idol" in st["relics"]:
            gold = int(round(gold * 1.3))
        st["gold"] += gold
        if "saints_ashes" in st["relics"]:
            st["hp"] = min(st["max_hp"], st["hp"] + 10)
        st["xp"] += e["xp"]
        while st["xp"] >= xp_needed(st["level"]):
            st["xp"] -= xp_needed(st["level"])
            st["level"] += 1; st["max_hp"] += 7; st["oath_bonus"] += 1
            st["hp"] = min(st["max_hp"], st["hp"] + 15)
        unowned = [r for r in RELICS if r not in st["relics"]]
        if unowned:
            pick = pick_reward(hero_id, unowned, rng)
            st["relics"].append(pick)
            if pick == "gilded_idol":
                st["max_hp"] += 5; st["hp"] += 5
        log.append((node, st["hp"], st["max_hp"], st["level"], st["gold"], list(st["relics"]), b.stats))
    return True, st, log, {}, "victory"


PATHS = [(a, b, c) for a in (0, 1) for b in (0, 1) for c in (0, 1)]


def _trial(task):
    hero_id, path, seed = task
    rng = random.Random(seed)
    ok, st, log, stats, fail = simulate_run(hero_id, rng, path)
    if ok:
        return (hero_id, path, True, "", st["level"], len(st["relics"]), st["hp"])
    return (hero_id, path, False, fail, 0, 0, 0)


def main():
    import multiprocessing as mp
    runs = int(sys.argv[1]) if len(sys.argv) > 1 else 300
    heroes = HEROES.keys()
    if len(sys.argv) > 2:
        heroes = [sys.argv[2]]
    print(f"Simulating {runs} runs per hero/path for {list(heroes)} ...", flush=True)
    tasks = []
    for hero_id in heroes:
        for pi, path in enumerate(PATHS):
            for i in range(runs):
                tasks.append((hero_id, path, 100000 * pi + i * 7 + sum(ord(ch) for ch in hero_id) + 13 * pi))
    agg = {h: dict(total=0, wins=0, deaths=Counter(), plens=Counter(), levels=[], relics=[], hp=[]) for h in heroes}
    path_wins = {h: Counter() for h in heroes}
    done = 0
    with mp.Pool(processes=min(11, os.cpu_count() or 4)) as pool:
        for hero_id, path, ok, fail, lvl, nrel, hp in pool.imap_unordered(_trial, tasks, chunksize=1):
            a = agg[hero_id]
            a["total"] += 1
            if ok:
                a["wins"] += 1
                path_wins[hero_id][path] += 1
                a["levels"].append(lvl); a["relics"].append(nrel); a["hp"].append(hp)
            else:
                a["deaths"][fail] += 1
            done += 1
            if done % 100 == 0:
                print(f"  progress {done}/{len(tasks)}", flush=True)
    for hero_id in heroes:
        a = agg[hero_id]
        lv = statistics.mean(a["levels"]) if a["levels"] else 0
        rl = statistics.mean(a["relics"]) if a["relics"] else 0
        hp = statistics.mean(a["hp"]) if a["hp"] else 0
        print(f"\n=== {hero_id.upper()} === overall {a['wins']}/{a['total']} = {a['wins']/a['total']*100:.1f}% | avg lvl {lv:.1f}, relics {rl:.1f}, hp at end {hp:.0f}")
        print("  first-attempt deaths by enemy:", dict(a["deaths"]))
        print("  path wins:", {f"{'G' if p[0]==0 else 'H'}-{'C' if p[1]==0 else 'B'}-{'A' if p[2]==0 else 'K'}": f"{path_wins[hero_id][p]}/{runs}" for p in PATHS})


if __name__ == "__main__":
    main()
