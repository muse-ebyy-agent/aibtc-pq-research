import { getSDK } from "@stacks/clarinet-sdk";
import { Cl, cvToValue, ClarityVersion, serializeCV } from "@stacks/transactions";
import { p256 } from "@noble/curves/nist.js";
import { sha256 } from "@noble/hashes/sha2.js";
import { randomBytes } from "node:crypto";
import { readFileSync } from "node:fs";

const simnet = await getSDK();
await simnet.initEmptySession({ enabled: true, api_url: "https://api.hiro.so", initial_height: 9698002, use_mainnet_wallets: true });
console.log("epoch", simnet.currentEpoch, "burn", simnet.burnBlockHeight, "stacks", simnet.stacksBlockHeight, "ClarityVersion:", ClarityVersion);

const DEP = "SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7";
const INSTANCE = `${DEP}.juice-savings-v2-instance`;
const HELPERS = "SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-safe-auth-helpers-v4";
const FAKFUN = "SP28MP1HQDJWQAFSQJN2HBAXBVP7H7THD1W2NYZVK";
const ADMIN = "SP3FGQ8Z7JY9BWYZ5WM53E0M9NK7WHJF0691NZ159";
const RECIP = "SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R";
const FEE_TO = "SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR";
const OTHER = "SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE";

function show(label, res) {
  console.log(label, "=>", JSON.stringify(cvToValue(res.result)));
  return res;
}
function stxBal(principal) {
  const assets = simnet.getAssetsMap();
  const stx = assets.get("STX");
  return stx ? (stx.get(principal) ?? 0n) : 0n;
}

const source = readFileSync("contracts/juice-savings-v2-instance.clar", "utf8");
show("deploy instance", simnet.deployContract("juice-savings-v2-instance", source, { clarityVersion: ClarityVersion.Clarity6 }, DEP));
console.log("instance:", INSTANCE);

// --- WebAuthn signing helpers ---
const priv = randomBytes(32);
const pub = p256.getPublicKey(priv, true);
const rpIdHash = sha256(new TextEncoder().encode("juiceofbtc.com"));
console.log("rpIdHash:", Buffer.from(rpIdHash).toString("hex"), "(contract const 1516f9ea...)");
const PREFIX = Buffer.from('{"type":"webauthn.get","challenge":"', "utf8");
const SUFFIX = Buffer.from('","origin":"https://juiceofbtc.com","crossOrigin":false}', "utf8");
function signAuth(authId, messageHashHex) {
  const challenge = Buffer.from(String(messageHashHex).replace(/^0x/, ""), "hex");
  const authData = Buffer.concat([Buffer.from(rpIdHash), Buffer.from([0x05]), Buffer.from([0, 0, 0, 1])]);
  const clientData = Buffer.concat([PREFIX, Buffer.from(challenge.toString("base64url"), "utf8"), SUFFIX]);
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
function ser(cv){ const s=serializeCV(cv); return typeof s==="string" ? Buffer.from(s.replace(/^0x/,""),"hex") : Buffer.from(s); }
function domainHash(wallet){
  return sha256(ser(Cl.tuple({
    name: Cl.stringAscii("smart-wallet-standard"),
    version: Cl.stringAscii("1.0.0"),
    "chain-id": Cl.uint(1),
    wallet: Cl.principal(wallet),
  })));
}
function paidHash(authId, amount, recipient, fee, feeTo) {
  const inner = sha256(ser(Cl.tuple({
    topic: Cl.stringAscii("stx-transfer-paid"),
    "auth-id": Cl.uint(authId),
    amount: Cl.uint(amount),
    recipient: Cl.principal(recipient),
    memo: Cl.none(),
    fee: Cl.uint(fee),
    "fee-to": Cl.principal(feeTo),
  })));
  const prefix = Buffer.from("534950303138","hex");
  return Buffer.from(sha256(Buffer.concat([prefix, Buffer.from(domainHash(INSTANCE)), Buffer.from(inner)]))).toString("hex");
}
function withFee(amount, recipient, authId, fee, feeTo, sender) {
  const auth = signAuth(authId, paidHash(authId, amount, recipient, fee, feeTo));
  return simnet.callPublicFn(INSTANCE, "stx-transfer-with-fee", [
    Cl.uint(amount), Cl.principal(recipient), Cl.none(), Cl.some(auth), Cl.uint(fee),
  ], sender);
}

// --- Onboard ---
show("onboard", simnet.callPublicFn(INSTANCE, "onboard", [
  Cl.buffer(pub), Cl.principal(ADMIN), Cl.none(),
  Cl.uint(100000000), Cl.uint(100000), Cl.uint(144),
], FAKFUN));
show("get-max-stx-gas-amount", simnet.callReadOnlyFn(INSTANCE, "get-max-stx-gas-amount", [], ADMIN));

// --- Fund safe 1000 STX ---
simnet.setLocalAccounts([DEP, ADMIN, RECIP, FEE_TO, OTHER, FAKFUN]);
simnet.mintSTX(DEP, 2000000000n);
show("fund transfer", simnet.transferSTX(1000000000, INSTANCE, DEP));
console.log("safe STX:", stxBal(INSTANCE).toString());

show("control fee=1000001 (expect err u4015)", withFee(1000000, RECIP, 1, 1000001, FEE_TO, FEE_TO));
show("spend 50 STX fee0", withFee(50000000, RECIP, 2, 0, FEE_TO, FEE_TO));
console.log("after spend50: recip:", stxBal(RECIP).toString(), "safe:", stxBal(INSTANCE).toString());

show("control T0 90STX now (expect ok, queued)", withFee(90000000, RECIP, 9, 100000, FEE_TO, FEE_TO));
show("pending op0", simnet.callReadOnlyFn(INSTANCE, "get-pending-operation", [Cl.uint(0)], ADMIN));
console.log("after T0: recip:", stxBal(RECIP).toString(), "(expect 50000000) feeTo:", stxBal(FEE_TO).toString(), "(expect 100000)");

const hT1 = paidHash(10, 90000000, RECIP, 100000, FEE_TO);
const authT1 = signAuth(10, hT1);
console.log("T1 signed at spent=50 state, hash:", hT1);

show("admin veto op0", simnet.callPublicFn(INSTANCE, "veto-operation", [Cl.uint(0), Cl.none(), Cl.none()], ADMIN));
simnet.mineEmptyBurnBlocks(146);
console.log("burn after mine:", simnet.burnBlockHeight);

show("withheld T1 after reset (expect ok, DIRECT)", simnet.callPublicFn(INSTANCE, "stx-transfer-with-fee", [
  Cl.uint(90000000), Cl.principal(RECIP), Cl.none(), Cl.some(authT1), Cl.uint(100000),
], FEE_TO));
show("pending op1 (expect none)", simnet.callReadOnlyFn(INSTANCE, "get-pending-operation", [Cl.uint(1)], ADMIN));
console.log("after T1: recip:", stxBal(RECIP).toString(), "(expect 140000000) feeTo:", stxBal(FEE_TO).toString(), "(expect 200000)");

show("replay T1 (expect err u4006)", simnet.callPublicFn(INSTANCE, "stx-transfer-with-fee", [
  Cl.uint(90000000), Cl.principal(RECIP), Cl.none(), Cl.some(authT1), Cl.uint(100000),
], FEE_TO));

const authT2 = signAuth(11, paidHash(11, 1000000, RECIP, 100000, FEE_TO));
show("fee-to mismatch sender=OTHER (expect err u4002)", simnet.callPublicFn(INSTANCE, "stx-transfer-with-fee", [
  Cl.uint(1000000), Cl.principal(RECIP), Cl.none(), Cl.some(authT2), Cl.uint(100000),
], OTHER));
console.log("final: safe:", stxBal(INSTANCE).toString(), "recip:", stxBal(RECIP).toString(), "feeTo:", stxBal(FEE_TO).toString(), "other:", stxBal(OTHER).toString());

// --- Extension A: token-lock only delays withheld sig (no cancellation) ---
// spent.stx now 90 (T1 direct). Sign T3 amount 90 at spent=90 (would queue: 90+90>100).
const authT3 = signAuth(12, paidHash(12, 90000000, RECIP, 100000, FEE_TO));
show("admin enable token-lock", simnet.callPublicFn(INSTANCE, "toggle-token-lock", [Cl.bool(true), Cl.none(), Cl.none()], ADMIN));
show("T3 while locked (expect err u4019)", simnet.callPublicFn(INSTANCE, "stx-transfer-with-fee", [
  Cl.uint(90000000), Cl.principal(RECIP), Cl.none(), Cl.some(authT3), Cl.uint(100000),
], FEE_TO));
show("admin disable token-lock", simnet.callPublicFn(INSTANCE, "toggle-token-lock", [Cl.bool(false), Cl.none(), Cl.none()], ADMIN));
simnet.mineEmptyBurnBlocks(146);
show("T3 after unlock+reset (expect ok DIRECT)", simnet.callPublicFn(INSTANCE, "stx-transfer-with-fee", [
  Cl.uint(90000000), Cl.principal(RECIP), Cl.none(), Cl.some(authT3), Cl.uint(100000),
], FEE_TO));
console.log("after T3: recip:", stxBal(RECIP).toString(), "(expect 230000000)");

// --- Extension B: execute-now-with-fee 2FA mirror controls ---
// Admin creates over-threshold op via sig-auth=none, fee 0 -> passkey-created=false
show("admin create op 150STX fee0", simnet.callPublicFn(INSTANCE, "stx-transfer-with-fee", [
  Cl.uint(150000000), Cl.principal(RECIP), Cl.none(), Cl.none(), Cl.uint(0),
], ADMIN));
show("pending op1 (admin-created)", simnet.callReadOnlyFn(INSTANCE, "get-pending-operation", [Cl.uint(1)], ADMIN));
show("admin execute-now-with-fee own op sig=none (expect err u4001)", simnet.callPublicFn(INSTANCE, "execute-pending-stx-transfer-now-with-fee", [
  Cl.uint(1), Cl.none(), Cl.none(), Cl.uint(0),
], ADMIN));
function execNowPaidHash(authId, opId, fee, feeTo) {
  const inner = sha256(ser(Cl.tuple({
    topic: Cl.stringAscii("execute-now-paid"),
    "auth-id": Cl.uint(authId),
    "op-id": Cl.uint(opId),
    fee: Cl.uint(fee),
    "fee-to": Cl.principal(feeTo),
  })));
  const prefix = Buffer.from("534950303138","hex");
  return Buffer.from(sha256(Buffer.concat([prefix, Buffer.from(domainHash(INSTANCE)), Buffer.from(inner)]))).toString("hex");
}
const authE = signAuth(20, execNowPaidHash(20, 1, 100000, FEE_TO));
show("passkey execute-now-with-fee op1 fee100000 (expect ok)", simnet.callPublicFn(INSTANCE, "execute-pending-stx-transfer-now-with-fee", [
  Cl.uint(1), Cl.none(), Cl.some(authE), Cl.uint(100000),
], FEE_TO));
console.log("after exec op1: recip:", stxBal(RECIP).toString(), "(expect 380000000) feeTo:", stxBal(FEE_TO).toString());

// --- Extension C: sBTC / USDCx fee cap controls ---
try { console.log("trait src len:", String(simnet.getContractSource("SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE.sip-010-trait-ft-standard")).length); } catch(e){ console.log("trait src ERR", e.message||e); }
show("sbtc get-balance warm", simnet.callReadOnlyFn("SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token", "get-balance", [Cl.principal(INSTANCE)], DEP));
console.log(simnet.executeCommand(`::mint_ft SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token.sbtc-token ${INSTANCE} 1000000`));
console.log(simnet.executeCommand(`::mint_ft SP120SBRBQJ00MCWS7TM5R8WJNTTKD5K0HFRC2CNE.usdcx.usdcx-token ${INSTANCE} 10000000`));
function sip010PaidHash(authId, amount, recipient, sip010Principal, fee, feeTo) {
  const inner = sha256(ser(Cl.tuple({
    topic: Cl.stringAscii("sip010-transfer-paid"),
    "auth-id": Cl.uint(authId),
    amount: Cl.uint(amount),
    recipient: Cl.principal(recipient),
    memo: Cl.none(),
    sip010: Cl.principal(sip010Principal),
    fee: Cl.uint(fee),
    "fee-to": Cl.principal(feeTo),
  })));
  const prefix = Buffer.from("534950303138","hex");
  return Buffer.from(sha256(Buffer.concat([prefix, Buffer.from(domainHash(INSTANCE)), Buffer.from(inner)]))).toString("hex");
}
const SBTC = "SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token";
const USDCX = "SP120SBRBQJ00MCWS7TM5R8WJNTTKD5K0HFRC2CNE.usdcx";
function sip010WithFee(amount, tokenPrincipal, tokenName, authId, fee, sender) {
  const auth = signAuth(authId, sip010PaidHash(authId, amount, RECIP, tokenPrincipal, fee, FEE_TO));
  return simnet.callPublicFn(INSTANCE, "sip010-transfer-with-fee", [
    Cl.uint(amount), Cl.principal(RECIP), Cl.none(), Cl.contractPrincipal(tokenPrincipal.split(".")[0], tokenPrincipal.split(".")[1]),
    Cl.stringAscii(tokenName), Cl.some(auth), Cl.uint(fee),
  ], sender);
}
show("sBTC fee=1001 (expect err u4015)", sip010WithFee(1000, SBTC, "sbtc-token", 30, 1001, FEE_TO));
for (const [label, fn] of [
  ["sBTC fee=1000 amount1000", () => sip010WithFee(1000, SBTC, "sbtc-token", 31, 1000, FEE_TO)],
  ["USDCx fee=1000001", () => sip010WithFee(1000, USDCX, "usdcx-token", 32, 1000001, FEE_TO)],
  ["USDCx fee=100000 amount1000", () => sip010WithFee(1000, USDCX, "usdcx-token", 33, 100000, FEE_TO)],
  ["sBTC wrong token-name", () => sip010WithFee(1000, SBTC, "sbtc-token-locked", 34, 1000, FEE_TO)],
]) {
  try { show(label, fn()); } catch (e) { console.log(label, "=> SIMNET LIMITATION:", String(e.message || e).slice(0, 220)); }
}
console.log("DONE2");

