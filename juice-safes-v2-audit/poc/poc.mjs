import { initSimnet } from "@stacks/clarinet-sdk";
import { Cl, cvToValue, deserializeCV } from "@stacks/transactions";
import { p256 } from "@noble/curves/nist.js";
import { sha256 } from "@noble/hashes/sha2.js";
import { randomBytes } from "node:crypto";

const simnet = await initSimnet("./Clarinet.toml", true);
const accounts = simnet.getAccounts();
console.log("accounts:", [...accounts.entries()]);
const deployer = accounts.get("deployer");
const INSTANCE = `${deployer}.juice-savings-v2-instance`;
const HELPERS = "SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-safe-auth-helpers-v4";
const FAKFUN = "SP28MP1HQDJWQAFSQJN2HBAXBVP7H7THD1W2NYZVK";
const ADMIN = "SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7";
const RECIP = "SP3FGQ8Z7JY9BWYZ5WM53E0M9NK7WHJF0691NZ159";
const FEE_TO = "SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R";
const OTHER = "SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR";
console.log("instance:", INSTANCE, "burn:", simnet.burnBlockHeight, "stacks:", simnet.stacksBlockHeight);

function show(label, res) {
  console.log(label, "=>", JSON.stringify(cvToValue(res.result)));
  return res;
}
function stxBal(principal) {
  const assets = simnet.getAssetsMap();
  const stx = assets.get("STX");
  return stx ? (stx.get(principal) ?? 0n) : 0n;
}

// --- WebAuthn signing helpers ---
const priv = randomBytes(32);
const pub = p256.getPublicKey(priv, true); // 33-byte compressed
const rpIdHash = sha256(new TextEncoder().encode("juiceofbtc.com"));
console.log("rpIdHash:", Buffer.from(rpIdHash).toString("hex"));
const PREFIX = Buffer.from('{"type":"webauthn.get","challenge":"', "utf8");
const SUFFIX = Buffer.from('","origin":"https://juiceofbtc.com","crossOrigin":false}', "utf8");
function b64url(buf) {
  return Buffer.from(buf).toString("base64url");
}
function signAuth(authId, messageHashHex) {
  const challenge = Buffer.from(messageHashHex.replace(/^0x/, ""), "hex");
  const authData = Buffer.concat([Buffer.from(rpIdHash), Buffer.from([0x05]), Buffer.from([0, 0, 0, 1])]);
  const clientData = Buffer.concat([PREFIX, Buffer.from(b64url(challenge), "utf8"), SUFFIX]);
  const digest = sha256(Buffer.concat([authData, sha256(clientData)]));
  const sig = p256.sign(digest, priv, { prehash: false });
  const sigBytes = sig.toCompactRawBytes ? sig.toCompactRawBytes() : sig;
  return Cl.tuple({
    "auth-id": Cl.uint(authId),
    pubkey: Cl.buffer(pub),
    signature: Cl.buffer(sigBytes),
    "authenticator-data": Cl.buffer(authData),
    "client-data-prefix": Cl.buffer(PREFIX),
    "client-data-suffix": Cl.buffer(SUFFIX),
  });
}
function paidHash(authId, amount, recipient, fee, feeTo) {
  const res = simnet.callReadOnlyFn(HELPERS, "build-stx-transfer-paid-hash", [
    Cl.tuple({
      "auth-id": Cl.uint(authId),
      amount: Cl.uint(amount),
      recipient: Cl.principal(recipient),
      memo: Cl.none(),
      fee: Cl.uint(fee),
      "fee-to": Cl.principal(feeTo),
    }),
  ], INSTANCE);
  const v = cvToValue(res.result);
  // buff value: {type:'buffer', value:'0x..'} or similar
  const hex = typeof v === "string" ? v : (v.value ?? v);
  return hex;
}
function withFee(amount, recipient, authId, fee, feeTo, sender) {
  const h = paidHash(authId, amount, recipient, fee, feeTo);
  const auth = signAuth(authId, h);
  return simnet.callPublicFn(INSTANCE, "stx-transfer-with-fee", [
    Cl.uint(amount), Cl.principal(recipient), Cl.none(), Cl.some(auth), Cl.uint(fee),
  ], sender);
}

// --- Onboard instance (tx-sender must be FAKFUN deployer) ---
show("onboard", simnet.callPublicFn(INSTANCE, "onboard", [
  Cl.buffer(pub), Cl.principal(ADMIN), Cl.none(),
  Cl.uint(100000000), Cl.uint(100000), Cl.uint(144),
], FAKFUN));
show("get-max-stx-gas-amount", simnet.callReadOnlyFn(INSTANCE, "get-max-stx-gas-amount", [], ADMIN));

// --- Fund safe with 1000 STX from deployer ---
show("fund", simnet.transferSTX(1000000000, INSTANCE, deployer));
console.log("safe STX:", stxBal(INSTANCE).toString(), "recip:", stxBal(RECIP).toString(), "feeTo:", stxBal(FEE_TO).toString());

// --- Control 0: cap assert, fee = cap+1 ---
show("control fee=1000001 (expect err u4015)", withFee(1000000, RECIP, 1, 1000001, FEE_TO, FEE_TO));

// --- Spend 50 STX direct (passkey, fee 0) -> spent.stx = 50 STX ---
show("spend 50 STX fee0", withFee(50000000, RECIP, 2, 0, FEE_TO, FEE_TO));
console.log("after spend50: recip:", stxBal(RECIP).toString(), "safe:", stxBal(INSTANCE).toString());

// --- Control 1: same-params sig submitted while spent=50 -> queues (50+90>100) ---
show("control T0 90STX now (expect ok, queued)", withFee(90000000, RECIP, 9, 100000, FEE_TO, FEE_TO));
show("pending op0", simnet.callReadOnlyFn(INSTANCE, "get-pending-operation", [Cl.uint(0)], ADMIN));
console.log("after T0: recip:", stxBal(RECIP).toString(), "(expect unchanged 50M) feeTo:", stxBal(FEE_TO).toString(), "(expect +100000)");

// --- Sign T1 (auth-id 10) at spent=50 state, WITHHOLD it ---
const hT1 = paidHash(10, 90000000, RECIP, 100000, FEE_TO);
const authT1 = signAuth(10, hT1);
console.log("T1 signed at spent=50 state, hash:", hT1);

// --- Admin vetoes queued op0 (veto window exists for queued path) ---
show("admin veto op0", simnet.callPublicFn(INSTANCE, "veto-operation", [Cl.uint(0), Cl.none(), Cl.none()], ADMIN));

// --- Mine past period expiry (cooldown 144) ---
simnet.mineEmptyBurnBlocks(146);
console.log("burn after mine:", simnet.burnBlockHeight);

// --- Submit withheld T1: spent reset -> direct execution, no pending op, no veto window ---
show("withheld T1 after reset (expect ok, DIRECT)", simnet.callPublicFn(INSTANCE, "stx-transfer-with-fee", [
  Cl.uint(90000000), Cl.principal(RECIP), Cl.none(), Cl.some(authT1), Cl.uint(100000),
], FEE_TO));
show("pending op1 (expect none: T1 did not queue)", simnet.callReadOnlyFn(INSTANCE, "get-pending-operation", [Cl.uint(1)], ADMIN));
console.log("after T1: recip:", stxBal(RECIP).toString(), "(expect 140M) feeTo:", stxBal(FEE_TO).toString(), "(expect 200000)");

// --- Control 2: replay T1 exact bytes -> expect err u4006 ---
show("replay T1 (expect err u4006)", simnet.callPublicFn(INSTANCE, "stx-transfer-with-fee", [
  Cl.uint(90000000), Cl.principal(RECIP), Cl.none(), Cl.some(authT1), Cl.uint(100000),
], FEE_TO));

// --- Control 3: fee-to mismatch (submit fresh sig as OTHER unsponsored) -> expect err u4002 ---
const hT2 = paidHash(11, 1000000, RECIP, 100000, FEE_TO);
const authT2 = signAuth(11, hT2);
show("fee-to mismatch sender=OTHER (expect err u4002)", simnet.callPublicFn(INSTANCE, "stx-transfer-with-fee", [
  Cl.uint(1000000), Cl.principal(RECIP), Cl.none(), Cl.some(authT2), Cl.uint(100000),
], OTHER));
console.log("final: safe:", stxBal(INSTANCE).toString(), "recip:", stxBal(RECIP).toString(), "feeTo:", stxBal(FEE_TO).toString(), "other:", stxBal(OTHER).toString());
console.log("DONE");
