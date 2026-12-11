#!/usr/bin/env python3
"""
Proof: the Dec 7 design's mandatory PQC emergency leaf is consensus-unenforceable
and recipient-unverifiable in a P2MR-like hidden Merkle tree.

Implements BIP-341 tagged hashes + BIP-360 (v0.12.1) P2MR script validation
steps verbatim in structure, with real P-521 ECDSA signatures (pure Python,
SEC 2 parameters) for ECC leaves. The tested logic is the Merkle/leaf-version/
script-execution layer -- exactly the layer at which a future ECC-leaf disable
would act. Signature sighash is a fixed 32-byte demo digest (stated openly);
the P-521 signature itself is real and verified.

Leaf versions are symbolic (the Dec 7 design does not assign numbers):
  ECC_VER = 0xC4, PQC_VER = 0xC6  (even, per BIP-341 leaf-version encoding;
  control byte = version | 0x01 per BIP-360).
"""
import hashlib, hmac, time, subprocess, json

# ---------- P-521 (secp521r1), SEC 2 parameters ----------
p = 2**521 - 1
a = p - 3
b = 0x0051953EB9618E1C9A1F929A21A0B68540EEA2DA725B99B315F3B8B489918EF109E156193951EC7E937B1652C0BD3BB1BF073573DF883D2C34F1EF451FD46B503F00
Gx = 0x00C6858E06B70404E9CD9E3ECB662395B4429C648139053FB521F828AF606B4D3DBAA14B5E77EFE75928FE1DC127A2FFA8DE3348B3C1856A429BF97E7E31C2E5BD66
Gy = 0x011839296A789A3BC0045C8A5FB42C7D1BD998F54449579B446817AFBD17273E662C97EE72995EF42640C550B9013FAD0761353C7086A272C24088BE94769FD16650
n = 0x01FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFA51868783BF2F966B7FCC0148F709A5D03BB5C9B8899C47AEBB6FB71E91386409
G = (Gx, Gy)

def inv(x, m): return pow(x % m, -1, m)
def add(P, Q):
    if P is None: return Q
    if Q is None: return P
    x1, y1 = P; x2, y2 = Q
    if x1 == x2 and (y1 + y2) % p == 0: return None
    if P == Q: lam = (3*x1*x1 + a) * inv(2*y1, p) % p
    else: lam = (y2 - y1) * inv(x2 - x1, p) % p
    x3 = (lam*lam - x1 - x2) % p
    return (x3, (lam*(x1 - x3) - y1) % p)
def mul(k, P=G):
    R = None
    while k:
        if k & 1: R = add(R, P)
        P = add(P, P); k >>= 1
    return R
def on_curve(P):
    x, y = P; return (y*y - (x**3 + a*x + b)) % p == 0
assert on_curve(G)

def ecdsa_sign(d, digest32):
    z = int.from_bytes(hashlib.sha512(digest32).digest(), 'big') >> (512 - 521 + 1) if False else int.from_bytes(hashlib.sha512(digest32).digest(), 'big') % n
    # deterministic k (RFC6979-style HMAC, simplified) for reproducibility
    k = int.from_bytes(hmac.new(d.to_bytes(66, 'big'), digest32, hashlib.sha512).digest(), 'big') % (n - 1) + 1
    R = mul(k); r = R[0] % n
    s = inv(k, n) * (z + r * d) % n
    if s > n // 2: s = n - s
    return r.to_bytes(66, 'big') + s.to_bytes(66, 'big')  # 132-byte P-521 sig

def ecdsa_verify(Q, digest32, sig132):
    r = int.from_bytes(sig132[:66], 'big'); s = int.from_bytes(sig132[66:], 'big')
    if not (1 <= r < n and 1 <= s < n): return False
    z = int.from_bytes(hashlib.sha512(digest32).digest(), 'big') % n
    w = inv(s, n); u1 = z * w % n; u2 = r * w % n
    P = add(mul(u1), mul(u2, Q))
    return P is not None and P[0] % n == r

def pk_compressed(Q):
    x, y = Q
    return bytes([0x02 | (y & 1)]) + x.to_bytes(66, 'big')  # 67 bytes

# ---------- BIP-341 tagged hashes / BIP-360 P2MR ----------
def tagged(tag, msg):
    t = hashlib.sha256(tag.encode()).digest()
    return hashlib.sha256(t + t + msg).digest()
def compact_size(i):
    if i < 253: return bytes([i])
    if i < 65536: return b'\xfd' + i.to_bytes(2, 'little')
    return b'\xfe' + i.to_bytes(4, 'little')
def tapleaf(v, script): return tagged("TapLeaf", bytes([v]) + compact_size(len(script)) + script)
def tapbranch(x, y):
    lo, hi = (x, y) if x < y else (y, x)
    return tagged("TapBranch", lo + hi)

ECC_VER, PQC_VER = 0xC4, 0xC6
OP_CHECKSIG = 0xAC
OP_RETURN = 0x6A
def push(data):
    assert len(data) < 76
    return bytes([len(data)]) + data

SIGHASH = hashlib.sha256(b"demo BIP342 sighash for flagship proof").digest()

def execute_script(script, stack, disabled_versions, version):
    """Minimal execution for the two script templates used here.
    Returns (ok, reason). OP_RETURN always fails (BIP-342: script fails).
    <67B pk> OP_CHECKSIG verifies a real P-521 ECDSA sig over SIGHASH."""
    if script == bytes([OP_RETURN]):
        return False, "script is OP_RETURN: execution fails unconditionally"
    if len(script) == 1 + 67 + 1 and script[0] == 67 and script[-1] == OP_CHECKSIG:
        pk = script[1:68]
        # decompress
        x = int.from_bytes(pk[1:], 'big'); parity = pk[0] & 1
        y2 = (x**3 + a*x + b) % p
        y = pow(y2, (p + 1)//4, p)  # p % 4 == 3
        if (y & 1) != parity: y = p - y
        if not stack: return False, "empty stack"
        ok = ecdsa_verify((x, y), SIGHASH, stack[0])
        return ok, "P-521 ECDSA verify " + ("OK" if ok else "FAILED")
    if len(script) == 1 + 48 + 1 and script[0] == 48 and script[-1] == OP_CHECKSIG:
        return False, "PQC checksig: no valid SHRINCS signature supplied (none exists for this demo pk)"
    return False, "unknown script template"

def p2mr_validate(q_root, witness, disabled_versions=frozenset()):
    """BIP-360 v0.12.1 Script Validation, steps in order.
    witness = [stack..., script, control_block]. Returns (ok, reason)."""
    if len(witness) < 2: return False, "witness stack < 2 elements"
    script = witness[-2]; c = witness[-1]
    if len(c) < 1 or (len(c) - 1) % 32 != 0: return False, "control block length != 1+32m"
    m = (len(c) - 1) // 32
    if m > 128: return False, "m > 128"
    if c[0] & 1 != 1: return False, "control byte low bit must be 1"
    v = c[0] & 0xFE
    k = tapleaf(v, script)
    for j in range(m):
        e = c[1+32*j:33+32*j]
        k = tapbranch(k, e)
    if k != q_root: return False, "Merkle root mismatch q != r"
    if m == 0: return True, "m=0: succeed immediately (BIP-360) -- not used in this proof"
    if v in disabled_versions:
        return False, f"leaf version 0x{v:02x} DISABLED by soft fork / Tripwire"
    return execute_script(script, witness[:-2], disabled_versions, v)

def build_tree(leaves):
    """leaves: list of (version, script). Depth-1 tree (2 leaves) for this proof.
    Returns (root, scriptPubKey, control_block_for_leaf_i list)."""
    assert len(leaves) == 2
    hs = [tapleaf(v, s) for v, s in leaves]
    root = tapbranch(hs[0], hs[1])
    spk = bytes([0x52, 0x20]) + root  # OP_2 OP_PUSHBYTES_32 <root>
    cbs = [bytes([leaves[i][0] | 1]) + hs[1-i] for i in range(2)]
    return root, spk, cbs

def main():
    out = {}
    # keys
    d_user = int.from_bytes(hashlib.sha256(b"user P-521 secret (demo)").digest(), 'big') % (n-1) + 1
    d_user2 = int.from_bytes(hashlib.sha256(b"user second P-521 secret (demo)").digest(), 'big') % (n-1) + 1
    Q_user, Q_user2 = mul(d_user), mul(d_user2)
    assert on_curve(Q_user) and on_curve(Q_user2)
    sig_user = ecdsa_sign(d_user, SIGHASH)
    assert len(sig_user) == 132 and ecdsa_verify(Q_user, SIGHASH, sig_user)

    ecc_script = push(pk_compressed(Q_user)) + bytes([OP_CHECKSIG])       # 69 B
    ecc_script2 = push(pk_compressed(Q_user2)) + bytes([OP_CHECKSIG])     # 69 B
    shrincs_pk = hashlib.sha256(b"demo SHRINCS pk_seed").digest()[:16] + hashlib.sha256(b"demo sl_root").digest()[:16] + hashlib.sha256(b"demo sf_root").digest()[:16]
    assert len(shrincs_pk) == 48
    pqc_script = push(shrincs_pk) + bytes([OP_CHECKSIG])                    # 50 B
    fake_pqc_script = bytes([OP_RETURN])                                    # 1 B, PQC version, always fails

    trees = {
        "T_compliant (ECC + PQC)": [(ECC_VER, ecc_script), (PQC_VER, pqc_script)],
        "T_ecc_only (ECC + ECC)": [(ECC_VER, ecc_script), (ECC_VER, ecc_script2)],
        "T_fake_pqc (ECC + PQC-version OP_RETURN)": [(ECC_VER, ecc_script), (PQC_VER, fake_pqc_script)],
    }
    print("=== 1. OUTPUT FORMAT: all three trees produce indistinguishable 34-byte scriptPubKeys ===")
    for name, leaves in trees.items():
        root, spk, cbs = build_tree(leaves)
        print(f"{name}: scriptPubKey={spk.hex()} len={len(spk)} root={root.hex()[:16]}...")
        out[name] = {"root": root.hex(), "spk_len": len(spk)}
    print("Recipient/consensus sees only OP_2 PUSH32 <root> (34 B). Leaf composition is NOT in the output.")

    print("\n=== 2. PRE-DISABLE: ECC spend of the ECC-ONLY tree validates (real P-521 sig) ===")
    root, spk, cbs = build_tree(trees["T_ecc_only (ECC + ECC)"])
    w = [sig_user, ecc_script, cbs[0]]
    ok, why = p2mr_validate(root, w)
    print(f"T_ecc_only ECC spend pre-disable: ok={ok} ({why})")
    assert ok

    print("\n=== 3. POST-DISABLE: same spend fails; enumerate EVERY leaf of T_ecc_only ===")
    ok, why = p2mr_validate(root, w, disabled_versions=frozenset({ECC_VER}))
    print(f"T_ecc_only ECC spend post-disable: ok={ok} ({why})")
    assert not ok
    for i, (v, s) in enumerate(trees["T_ecc_only (ECC + ECC)"]):
        sig = ecdsa_sign(d_user if i == 0 else d_user2, SIGHASH)
        ok_i, why_i = p2mr_validate(root, [sig, s, cbs[i]], disabled_versions=frozenset({ECC_VER}))
        print(f"  leaf {i} version=0x{v:02x}: post-disable spend ok={ok_i} ({why_i})")
        assert not ok_i
    print("=> T_ecc_only has NO valid spend after ECC disable. UTXO permanently unspendable,")
    print("   although its output was consensus-valid and spendable the day before.")

    print("\n=== 4. FAKE-PQC tree: PQC leaf VERSION present, PQC path unusable ===")
    root3, spk3, cbs3 = build_tree(trees["T_fake_pqc (ECC + PQC-version OP_RETURN)"])
    ok_e, why_e = p2mr_validate(root3, [sig_user, ecc_script, cbs3[0]])
    print(f"T_fake_pqc ECC spend pre-disable: ok={ok_e} ({why_e})")
    ok_p, why_p = p2mr_validate(root3, [b"\x00"*548, fake_pqc_script, cbs3[1]])
    print(f"T_fake_pqc PQC-version leaf spend (any stack): ok={ok_p} ({why_p})")
    ok_e2, why_e2 = p2mr_validate(root3, [sig_user, ecc_script, cbs3[0]], disabled_versions=frozenset({ECC_VER}))
    print(f"T_fake_pqc ECC spend post-disable: ok={ok_e2} ({why_e2})")
    assert ok_e and not ok_p and not ok_e2
    print("=> A leaf-version presence check (even if consensus added one at spend time)")
    print("   cannot distinguish this tree from T_compliant without executing the PQC leaf,")
    print("   and cannot verify key ownership at all: a 48-byte SHRINCS pk is random-looking")
    print("   bytes; a pk with no known secret is indistinguishable from a real one.")

    print("\n=== 5. RECIPIENT VERIFICATION COST: tree disclosure vs 32-byte program ===")
    for name, leaves in trees.items():
        disclosure = sum(1 + len(compact_size(len(s))) + len(s) for v, s in leaves)
        print(f"{name}: full-tree disclosure = {disclosure} B (versions+scripts) vs witness program = 32 B")
    print("The Dec 7 design text (t/3338) specifies no tree-disclosure, descriptor, or")
    print("recipient-verification standard. A recipient given only the address cannot verify")
    print("that a usable PQC leaf naming their key is in the tree.")

    print("\n=== 6. KEYGEN INCENTIVE TO SKIP THE PQC LEAF (measured) ===")
    # SHA256 compression throughput via hashlib on 64-byte blocks
    data = b"\x00" * (64 * 200000)
    t0 = time.time(); hashlib.sha256(data).digest(); dt = time.time() - t0
    comp_per_sec = 200000 / dt
    print(f"SHA256 throughput: {comp_per_sec:,.0f} compressions/sec (hashlib, this VM)")
    for label, comps in [("SHRINCS keygen min (UXMSS d31 / BXMSS d5)", 309054),
                          ("SHRINCS keygen (UXMSS d255 / BXMSS d8, 256 sigs)", 425982)]:
        print(f"  {label}: {comps:,} compressions = {comps/comp_per_sec*1000:.1f} ms/address; "
              f"1,000,000 addresses = {comps*1_000_000/comp_per_sec/3600:.2f} core-hours")
    # OpenSSL P-521 keygen timing
    t0 = time.time()
    for _ in range(20):
        subprocess.run(["openssl", "genpkey", "-genparam", "-algorithm", "EC", "-pkeyopt", "ec_paramgen_curve:P-521", "-out", "/dev/null"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    # genparam is not keygen; do real keygen via pkeyutl-independent route: use openssl ecparam -genkey
    t0 = time.time(); N = 20
    for _ in range(N):
        subprocess.run(["openssl", "ecparam", "-name", "secp521r1", "-genkey", "-noout", "-out", "/dev/null"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    dt = time.time() - t0
    print(f"OpenSSL 3.0.13 P-521 keygen (incl. process spawn): {dt/N*1000:.1f} ms/key over {N} runs")
    print("ECC-only address generation needs only the P-521 keygen (or a BIP32 public")
    print("derivation from an xpub: zero secret-key operations). Compliant generation")
    print("additionally needs a SHRINCS keygen per fresh PQC key, and SHRINCS has no")
    print("public derivation: keygen inputs are a 48-byte secret seed (SHRINCS.md")
    print("'Key Generation Inputs'), so a watch-only/xpub-only generator cannot derive")
    print("fresh SHRINCS pks at all -- it must reuse one pk or hold a pre-generated list.")

    print("\n=== 7. CONTRAST: Taproot key path is explicit in the output ===")
    print("P2TR scriptPubKey commits to a tweaked pubkey Q (32 B x-only). The key-path")
    print("spend condition is therefore verifiable from the output alone: a recipient")
    print("checks Q against their internal key + tree root. P2MR removes the internal")
    print("key (BIP-360: 'without committing to an internal key'), so NO spend condition")
    print("is verifiable from the output alone. That removal is what makes the Dec 7")
    print("design's emergency-path guarantee unverifiable where Taproot's is not.")

    print("\nALL ASSERTIONS PASSED")

if __name__ == "__main__":
    main()
