#!/usr/bin/env python3
"""Monte-Carlo balance simulator for OATHFALL (mirrors the Godot rules).

Battles are fought on a shared 8x8 sigil board (six gem types): swap two
orthogonally adjacent sigils, resolve 3+ matches into Oathstrike triggers,
and let gravity cascades chain. Run progression (heroes, relics, abilities,
camps, enemies, acts, rewards and XP) matches scripts/core/game_data.gd.

Run: python3 tools/balance_sim.py [runs] [hero_id]
"""
import random, sys, os, math, copy, statistics
from collections import Counter

COLS, ROWS = 8, 8
GEMS = 6
SIZE = COLS * ROWS
EMPTY = -1
P, E = 1, 2  # acting side markers (the sigils themselves have no owner)

# ---------------------------------------------------------------- data
HEROES = {
    "knight": dict(name="Ser Aldric Vane", hp=66, oath=8, aether=4,
                   abilities=["shield_bash", "lay_on_hands", "iron_vow"]),
    "ranger": dict(name="Wren Shadowmoor", hp=56, oath=10, aether=4,
                   abilities=["pinning_shot", "hunters_mark", "volley"]),
    "sorcerer": dict(name="Elowen Grimm", hp=48, oath=7, aether=4,
                     abilities=["arcane_bolt", "siphon_flame", "pyre_of_judgement"]),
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
# ---------------------------------------------------------------- RNG
MASK64 = (1 << 64) - 1


class GemRNG:
    """Small deterministic xorshift* RNG whose state can be cloned cheaply."""
    __slots__ = ("s",)

    DEFAULT_SEED = 0x9E3779B97F4A7C15

    def __init__(self, seed=None):
        if seed is None or int(seed) & MASK64 == 0:
            seed = self.DEFAULT_SEED
        self.s = int(seed) & MASK64

    @staticmethod
    def from_state(state):
        r = GemRNG.__new__(GemRNG)
        r.s = int(state) & MASK64 or GemRNG.DEFAULT_SEED
        return r

    def clone(self):
        r = GemRNG.__new__(GemRNG)
        r.s = self.s
        return r

    def rand6(self):
        x = self.s
        x ^= (x >> 12)
        x ^= (x << 25) & MASK64
        x ^= (x >> 27)
        self.s = x
        return ((x * 2685821657736338717) & MASK64) % GEMS


def godot_round(x):
    """Godot's round(): nearest integer, ties away from zero."""
    return int(math.floor(x + 0.5)) if x >= 0 else int(math.ceil(x - 0.5))


# ---------------------------------------------------------------- match-3 board
# Precomputed column traversal order (bottom row to top row) and masks for
# contiguous vertical runs, used by match detection.
COL_INDICES = [[r * COLS + c for r in range(ROWS - 1, -1, -1)] for c in range(COLS)]
COL_RUN_MASKS = [[[0] * (ROWS + 1) for _ in range(ROWS)] for _ in range(COLS)]
for _c in range(COLS):
    for _r in range(ROWS):
        _m = 0
        for _ln in range(1, ROWS - _r + 1):
            _m |= 1 << ((_r + _ln - 1) * COLS + _c)
            COL_RUN_MASKS[_c][_r][_ln] = _m


def find_matches(g):
    """Returns (triggers, matched_cell_bitmask) for all current 3+ runs.

    Horizontal and vertical runs are counted separately (a crossing counts
    both). Triggers: length 3 -> 1, length 4 -> 2, length 5+ -> 3.
    """
    trig = 0
    mask = 0
    for r in range(ROWS):
        base = r * COLS
        c = 0
        while c < COLS:
            t = g[base + c]
            c2 = c + 1
            while c2 < COLS and g[base + c2] == t:
                c2 += 1
            ln = c2 - c
            if ln >= 3:
                trig += 3 if ln >= 5 else ln - 2
                mask |= ((1 << ln) - 1) << (base + c)
            c = c2
    for c in range(COLS):
        r = 0
        while r < ROWS:
            t = g[r * COLS + c]
            r2 = r + 1
            while r2 < ROWS and g[r2 * COLS + c] == t:
                r2 += 1
            ln = r2 - r
            if ln >= 3:
                trig += 3 if ln >= 5 else ln - 2
                mask |= COL_RUN_MASKS[c][r][ln]
            r = r2
    return trig, mask


def run_triggers_at(g, idx):
    """Trigger count of horizontal + vertical runs through idx (assuming idx
    is part of a just-completed swap)."""
    r = idx >> 3
    c = idx & 7
    t = g[idx]
    base = r * COLS
    l = c
    while l > 0 and g[base + l - 1] == t:
        l -= 1
    rr = c
    while rr < COLS - 1 and g[base + rr + 1] == t:
        rr += 1
    ln = rr - l + 1
    out = (3 if ln >= 5 else ln - 2) if ln >= 3 else 0
    u = r
    while u > 0 and g[(u - 1) * COLS + c] == t:
        u -= 1
    d = r
    while d < ROWS - 1 and g[(d + 1) * COLS + c] == t:
        d += 1
    ln = d - u + 1
    if ln >= 3:
        out += 3 if ln >= 5 else ln - 2
    return out


def match_at(g, idx):
    r = idx >> 3
    c = idx & 7
    t = g[idx]
    base = r * COLS
    n = 1
    cc = c - 1
    while cc >= 0 and g[base + cc] == t:
        n += 1
        cc -= 1
    cc = c + 1
    while cc < COLS and g[base + cc] == t:
        n += 1
        cc += 1
    if n >= 3:
        return True
    n = 1
    rr = r - 1
    while rr >= 0 and g[rr * COLS + c] == t:
        n += 1
        rr -= 1
    rr = r + 1
    while rr < ROWS and g[rr * COLS + c] == t:
        n += 1
        rr += 1
    return n >= 3


def has_valid_swap(g):
    for r in range(ROWS):
        base = r * COLS
        for c in range(COLS - 1):
            i = base + c
            j = i + 1
            if g[i] != g[j]:
                g[i], g[j] = g[j], g[i]
                ok = match_at(g, i) or match_at(g, j)
                g[i], g[j] = g[j], g[i]
                if ok:
                    return True
    for r in range(ROWS - 1):
        base = r * COLS
        nb = base + COLS
        for c in range(COLS):
            i = base + c
            j = nb + c
            if g[i] != g[j]:
                g[i], g[j] = g[j], g[i]
                ok = match_at(g, i) or match_at(g, j)
                g[i], g[j] = g[j], g[i]
                if ok:
                    return True
    return False


def legal_swaps_with_static(g):
    """All legal swaps as (idx_a, idx_b, first_wave_triggers), deterministic order."""
    out = []
    for r in range(ROWS):
        base = r * COLS
        for c in range(COLS - 1):
            i = base + c
            j = i + 1
            if g[i] != g[j]:
                g[i], g[j] = g[j], g[i]
                t = run_triggers_at(g, i) + run_triggers_at(g, j)
                g[i], g[j] = g[j], g[i]
                if t:
                    out.append((i, j, t))
    for r in range(ROWS - 1):
        base = r * COLS
        nb = base + COLS
        for c in range(COLS):
            i = base + c
            j = nb + c
            if g[i] != g[j]:
                g[i], g[j] = g[j], g[i]
                t = run_triggers_at(g, i) + run_triggers_at(g, j)
                g[i], g[j] = g[j], g[i]
                if t:
                    out.append((i, j, t))
    return out


def best_static_immediate(g):
    """Best first-wave trigger count available from a stable board (static leaf)."""
    best = 0
    for r in range(ROWS):
        base = r * COLS
        for c in range(COLS - 1):
            i = base + c
            j = i + 1
            if g[i] != g[j]:
                g[i], g[j] = g[j], g[i]
                t = run_triggers_at(g, i) + run_triggers_at(g, j)
                g[i], g[j] = g[j], g[i]
                if t > best:
                    best = t
    for r in range(ROWS - 1):
        base = r * COLS
        nb = base + COLS
        for c in range(COLS):
            i = base + c
            j = nb + c
            if g[i] != g[j]:
                g[i], g[j] = g[j], g[i]
                t = run_triggers_at(g, i) + run_triggers_at(g, j)
                g[i], g[j] = g[j], g[i]
                if t > best:
                    best = t
    return best


def generate_board(rng):
    """Full 8x8 board with no initial matches and at least one legal swap."""
    while True:
        g = [0] * SIZE
        for r in range(ROWS):
            base = r * COLS
            for c in range(COLS):
                f1 = -1
                f2 = -1
                if c >= 2:
                    a = g[base + c - 1]
                    b = g[base + c - 2]
                    if a == b:
                        f1 = a
                if r >= 2:
                    a = g[base - COLS + c]
                    b = g[base - 2 * COLS + c]
                    if a == b:
                        f2 = a
                t = rng.rand6()
                while t == f1 or t == f2:
                    t = rng.rand6()
                g[base + c] = t
        if has_valid_swap(g):
            return g


def clear_and_fill(g, mask, rng):
    """Remove matched cells, compact columns down, refill from the top."""
    while mask:
        lsb = mask & -mask
        g[lsb.bit_length() - 1] = EMPTY
        mask ^= lsb
    for c in range(COLS):
        w = (ROWS - 1) * COLS + c
        for idx in COL_INDICES[c]:
            v = g[idx]
            if v != EMPTY:
                if w != idx:
                    g[w] = v
                    g[idx] = EMPTY
                w -= COLS
        while w >= c:
            g[w] = rng.rand6()
            w -= COLS


def simulate_resolve(g, rng):
    """Fully resolve cascades on grid `g` with cloned rng, returning total triggers.

    Mutates `g` and `rng`; redeals if the stable board has no legal swaps.
    """
    total = 0
    while True:
        trig, mask = find_matches(g)
        if trig == 0:
            break
        total += trig
        clear_and_fill(g, mask, rng)
    if not has_valid_swap(g):
        g[:] = generate_board(rng)
    return total


class Board:
    __slots__ = ("g",)

    def __init__(self, rng):
        self.g = generate_board(rng)

    def reset(self, rng):
        self.g = generate_board(rng)

    def has_valid_swap(self):
        return has_valid_swap(self.g)

    def valid_swaps(self):
        return legal_swaps_with_static(self.g)


# ---------------------------------------------------------------- AI
TRIGGER_VALUE = 100.0
LEAF_WEIGHT = 0.35
INF = 1e18


def best_player_reply_value(g, rng_state):
    """Minimum enemy score after the player's best one-ply reply.

    Player swaps are fully resolved with cloned deterministic RNG state; the
    leaf favours the enemy, who is then the side to move.
    """
    swaps = legal_swaps_with_static(g)
    if not swaps:
        rng = GemRNG.from_state(rng_state)
        g[:] = generate_board(rng)
        swaps = legal_swaps_with_static(g)
    best_trig = -1
    tied_boards = []
    for i, j, _ in swaps:
        gg = g[:]
        gg[i], gg[j] = gg[j], gg[i]
        rng = GemRNG.from_state(rng_state)
        p_trig = simulate_resolve(gg, rng)
        if p_trig > best_trig:
            best_trig = p_trig
            tied_boards = [gg]
        elif p_trig == best_trig:
            tied_boards.append(gg)
    # The trigger term (100 each) dominates the small leaf; the player breaks
    # ties by leaving the enemy the least immediate value.
    leaf = min(best_static_immediate(gg) for gg in tied_boards)
    return -best_trig * TRIGGER_VALUE + LEAF_WEIGHT * leaf


def choose_enemy_swap(g, rng_state, depth):
    """Deterministic AI swap choice for the enemy.

    Every legal swap is applied on a clone and fully resolved with a clone of
    the current RNG state. Depth 1 scores immediate enemy triggers plus a small
    static leaf (player to move: negative). Depth 2 additionally evaluates the
    player's best one-ply reply for every enemy candidate, then adds a small
    static leaf for the enemy (side to move after the reply).
    """
    swaps = legal_swaps_with_static(g)
    if not swaps:
        return None
    depth = max(1, int(depth or 1))
    resolved = []
    for i, j, static_t in swaps:
        gg = g[:]
        gg[i], gg[j] = gg[j], gg[i]
        rng = GemRNG.from_state(rng_state)
        total = simulate_resolve(gg, rng)
        resolved.append((total, static_t, i, j, gg, rng.s))
    if depth <= 1:
        best_score = -INF
        best_pair = None
        for total, _static_t, i, j, gg, _rs in resolved:
            # Side to move after the enemy's move is the player: negative leaf.
            score = total * TRIGGER_VALUE - LEAF_WEIGHT * best_static_immediate(gg)
            if score > best_score:
                best_score = score
                best_pair = (i, j)
        return best_pair
    resolved.sort(key=lambda item: (-item[0], -item[1], item[2], item[3]))
    best_score = -INF
    best_pair = None
    for total, _static_t, i, j, gg, rs in resolved:
        reply_val = best_player_reply_value(gg, rs)
        score = total * TRIGGER_VALUE + reply_val
        if score > best_score:
            best_score = score
            best_pair = (i, j)
    return best_pair


# ---------------------------------------------------------------- combat
class Battle:
    def __init__(self, hero_id, enemy_id, st, rng, ai_depth=None):
        self.hero_id = hero_id
        self.h = HEROES[hero_id]
        self.eid = enemy_id
        self.e = ENEMIES[enemy_id]
        self.st = st  # run state dict
        self.rel = set(st["relics"])
        self.gem_rng = GemRNG(rng.getrandbits(64))
        self.b = Board(self.gem_rng)
        self.p_hp = max(1, min(st["hp"], st["max_hp"]))
        self.p_max = st["max_hp"]
        self.p_block = 0
        self.p_aether = self.h["aether"]
        self.p_weak = 0
        self.p_poison = 0
        self.e_hp = self.e["hp"]
        self.e_max = self.e["hp"]
        self.e_block = 0
        self.e_vuln = 2 if "hunters_ledger" in self.rel else 0
        self.e_weak = 0
        self.e_poison = 0
        self.special_in = self.e["every"]
        self.next_oath_bonus = 0
        self.next_oath_extra = 0
        self.first_oath_done = False
        self.iron_rose_used = False
        self.potion_used = False
        self.ai_depth = int(ai_depth) if ai_depth is not None else int(self.e.get("depth", 2))
        self.stats = dict(turns=0, p_oaths=0)
        self.done = False
        self.win = False

    # --- damage helpers
    def deal_to_enemy(self, base, ignore_block=False):
        mult = 1.0
        if self.p_weak > 0:
            mult *= 0.75
        if self.e_vuln > 0:
            mult *= 1.5
        raw = max(0, godot_round(base * mult))
        blocked = 0
        if not ignore_block and self.e_block > 0:
            blocked = min(self.e_block, raw)
            self.e_block -= blocked
        dealt = raw - blocked
        self.e_hp = max(0, self.e_hp - dealt)
        return dealt, blocked

    def deal_to_player(self, base, pierce=False):
        mult = 0.75 if self.e_weak > 0 else 1.0
        raw = max(0, godot_round(base * mult))
        blocked = 0
        if not pierce and self.p_block > 0:
            blocked = min(self.p_block, raw)
            self.p_block -= blocked
        dealt = raw - blocked
        self.p_hp = max(0, self.p_hp - dealt)
        if self.p_hp <= 0 and "iron_rose" in self.rel and not self.iron_rose_used:
            self.iron_rose_used = True
            self.p_hp = 1
            self.p_block += 8
        return dealt, blocked

    def heal_player(self, n):
        before = self.p_hp
        self.p_hp = min(self.p_max, self.p_hp + n)
        return self.p_hp - before

    def _cast(self, ab):
        wick = "witchfire_wick" in self.rel
        bonus = (2 if self.hero_id == "sorcerer" else 0) + (2 if wick else 0)
        heal_b = 2 if wick else 0
        if ab == "shield_bash":
            self.deal_to_enemy(6)
            self.p_block += 8
        elif ab == "lay_on_hands":
            self.heal_player(14 + heal_b)
        elif ab == "iron_vow":
            self.p_block += 12
            self.next_oath_bonus += 6
        elif ab == "pinning_shot":
            self.deal_to_enemy(8)
            self.p_block += 6
            self.e_weak = min(6, self.e_weak + 2)
        elif ab == "hunters_mark":
            self.e_vuln = min(8, self.e_vuln + 2)
        elif ab == "volley":
            self.next_oath_extra += 1
        elif ab == "arcane_bolt":
            self.deal_to_enemy(8 + bonus)
        elif ab == "siphon_flame":
            self.deal_to_enemy(4 + bonus)
            self.heal_player(4 + heal_b)
        elif ab == "pyre_of_judgement":
            self.deal_to_enemy(12 + bonus)
            self.e_vuln = min(8, self.e_vuln + 2)

    def player_casts(self):
        guard = 0
        while guard < 10 and self.e_hp > 0:
            guard += 1
            h = self.hero_id
            a = self.p_aether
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
            self.first_oath_done = True
            count += 1
        if count > 0 and self.next_oath_extra > 0:
            count += self.next_oath_extra
            self.next_oath_extra = 0
        first = True
        for _ in range(count):
            base = self.st["oath_base"] + self.st.get("oath_bonus", 0)
            if "ember_sigil" in self.rel:
                base += 2
            if "executioners_hood" in self.rel and self.e_hp <= int(self.e_max * 0.35):
                base += 3
            if first and self.next_oath_bonus > 0:
                base += self.next_oath_bonus
                self.next_oath_bonus = 0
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

    def apply_enemy_oath(self, triggers, chain):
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

    def resolve_waves(self, actor):
        chain = 0
        while True:
            triggers, mask = find_matches(self.b.g)
            if triggers == 0:
                break
            chain += 1
            if actor == P:
                self.apply_player_oath(triggers, chain)
            else:
                self.apply_enemy_oath(triggers, chain)
            if self.e_hp <= 0:
                self.done = True
                self.win = True
                return
            if self.p_hp <= 0:
                self.done = True
                self.win = False
                return
            clear_and_fill(self.b.g, mask, self.gem_rng)
        if not self.b.has_valid_swap():
            self.b.reset(self.gem_rng)

    def choose_player_swap(self):
        if not self.b.has_valid_swap():
            self.b.reset(self.gem_rng)
        swaps = self.b.valid_swaps()
        state = self.gem_rng.s
        best_total = -1
        tied = []
        for i, j, _ in swaps:
            gg = self.b.g[:]
            gg[i], gg[j] = gg[j], gg[i]
            rng = GemRNG.from_state(state)
            total = simulate_resolve(gg, rng)
            if total > best_total:
                best_total = total
                tied = [(i, j, gg)]
            elif total == best_total:
                tied.append((i, j, gg))
        if not tied:
            return None
        if len(tied) == 1:
            return tied[0][0], tied[0][1]
        # Small lookahead tie-break: leave the enemy the least immediate value.
        best_pair = None
        best_opp = INF
        for i, j, gg in tied:
            opp = best_static_immediate(gg)
            if opp < best_opp:
                best_opp = opp
                best_pair = (i, j)
        return best_pair

    def execute_enemy_special(self):
        sp = self.e["special"]
        if "dmg" in sp:
            self.deal_to_player(int(sp["dmg"]))
        if "block" in sp:
            self.e_block += int(sp["block"])
        if "heal" in sp:
            self.e_hp = min(self.e_max, self.e_hp + int(sp["heal"]))
        if "poison" in sp:
            self.p_poison += int(sp["poison"])
        if "weak" in sp:
            self.p_weak = min(6, self.p_weak + int(sp["weak"]))
        if self.p_hp <= 0:
            self.done = True
            self.win = False

    def drink_if_needed(self):
        if (not self.potion_used and self.st["potions"] > 0
                and self.p_hp <= int(self.p_max * 0.42) and self.p_hp < self.p_max):
            self.st["potions"] -= 1
            self.potion_used = True
            self.heal_player(16)

    def player_turn(self):
        # Start of turn: Block resets, Aegis Shard, Aether, Blight tick.
        self.potion_used = False
        self.p_block = 4 if "aegis_shard" in self.rel else 0
        gain = 1 + (1 if "oathkeepers_seal" in self.rel else 0)
        self.p_aether = min(10, self.p_aether + gain)
        if self.p_poison > 0:
            pd = self.p_poison
            self.p_poison -= 1
            self.deal_to_player(pd, pierce=True)
            if self.p_hp <= 0:
                self.done = True
                self.win = False
                return
        # Abilities and at most one potion before the swap.
        self.player_casts()
        if self.e_hp <= 0:
            self.done = True
            self.win = True
            return
        self.drink_if_needed()
        # Swap and resolve all player waves.
        self.stats["turns"] += 1
        pair = self.choose_player_swap()
        if pair is None:
            self.b.reset(self.gem_rng)
            pair = self.choose_player_swap()
        i, j = pair
        g = self.b.g
        g[i], g[j] = g[j], g[i]
        self.resolve_waves(P)
        if self.done:
            return
        if self.p_weak > 0:
            self.p_weak -= 1

    def enemy_turn(self):
        # Enemy Block expires at the start of its own turn; Blight ticks.
        self.e_block = 0
        if self.e_poison > 0:
            pd = self.e_poison
            self.e_poison -= 1
            self.e_hp = max(0, self.e_hp - pd)
            if self.e_hp <= 0:
                self.done = True
                self.win = True
                return
        # Special countdown resolves before the enemy swap.
        self.special_in -= 1
        if self.special_in <= 0:
            self.special_in = self.e["every"]
            self.execute_enemy_special()
            if self.done:
                return
        if not self.b.has_valid_swap():
            self.b.reset(self.gem_rng)
        pair = choose_enemy_swap(self.b.g, self.gem_rng.s, self.ai_depth)
        if pair is None:
            self.b.reset(self.gem_rng)
            pair = choose_enemy_swap(self.b.g, self.gem_rng.s, self.ai_depth)
        if pair is None:
            return
        i, j = pair
        g = self.b.g
        g[i], g[j] = g[j], g[i]
        self.resolve_waves(E)
        if self.done:
            return
        if self.e_vuln > 0:
            self.e_vuln -= 1
        if self.e_weak > 0:
            self.e_weak -= 1

    def run(self, max_turns=32):
        while not self.done and self.stats["turns"] < max_turns:
            self.player_turn()
            if self.done:
                break
            self.enemy_turn()
        if not self.done:
            self.win = False  # timeout counted as loss
        if self.win:
            self.st["hp"] = max(1, min(self.p_max, self.p_hp))
        else:
            self.st["hp"] = max(0, self.p_hp)
        return self.win


# ---------------------------------------------------------------- progression
def roll_rewards(unowned, rng):
    picks = []
    pool = list(unowned)
    while len(picks) < 3 and pool:
        weights = [RARITY_W[RELICS[x][0]] for x in pool]
        x = rng.choices(pool, weights=weights, k=1)[0]
        picks.append(x)
        pool.remove(x)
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
                        st["max_hp"] += 5
                        st["hp"] += 5
            if st["potions"] < 2 and st["gold"] >= 24 and st["hp"] < st["max_hp"]:
                st["gold"] -= 24
                st["potions"] += 1
            if st["gold"] >= 40:
                st["gold"] -= 40
                st["oath_bonus"] += 1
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
            gold = godot_round(gold * 1.3)
        st["gold"] += gold
        if "saints_ashes" in st["relics"]:
            st["hp"] = min(st["max_hp"], st["hp"] + 10)
        st["xp"] += e["xp"]
        while st["xp"] >= xp_needed(st["level"]):
            st["xp"] -= xp_needed(st["level"])
            st["level"] += 1
            st["max_hp"] += 7
            st["oath_bonus"] += 1
            st["hp"] = min(st["max_hp"], st["hp"] + 15)
        unowned = [r for r in RELICS if r not in st["relics"]]
        if unowned:
            pick = pick_reward(hero_id, unowned, rng)
            st["relics"].append(pick)
            if pick == "gilded_idol":
                st["max_hp"] += 5
                st["hp"] += 5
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
    runs = int(sys.argv[1]) if len(sys.argv) > 1 else 24
    heroes = list(HEROES.keys())
    if len(sys.argv) > 2:
        heroes = [sys.argv[2]]
    print(f"Simulating {runs} match-3 runs per hero/path for {heroes} ...", flush=True)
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
                a["levels"].append(lvl)
                a["relics"].append(nrel)
                a["hp"].append(hp)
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
