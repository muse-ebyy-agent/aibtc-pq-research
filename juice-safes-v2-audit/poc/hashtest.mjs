import { Cl, serializeCV } from "@stacks/transactions";
import { sha256 } from "@noble/hashes/sha2.js";
function ser(cv){ const s=serializeCV(cv); return typeof s==="string" ? Buffer.from(s.replace(/^0x/,""),"hex") : Buffer.from(s); }
function domainHash(wallet){
  return sha256(ser(Cl.tuple({
    name: Cl.stringAscii("smart-wallet-standard"),
    version: Cl.stringAscii("1.0.0"),
    "chain-id": Cl.uint(1),
    wallet: Cl.principal(wallet),
  })));
}
function stxPaidHash(wallet, authId, amount, recipient, fee, feeTo){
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
  return Buffer.from(sha256(Buffer.concat([prefix, Buffer.from(domainHash(wallet)), Buffer.from(inner)]))).toString("hex");
}
const BURN="SP000000000000000000002Q6VF78";
console.log("savings fee100000:", stxPaidHash("SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-savings-v2",7,10000000,BURN,100000,BURN));
console.log("expected live    : 3e3841be6a745d5a8a8f357f8b5c9439111b5e48807f8c679c2e40fc65b3df1a");
console.log("trading fee100000:", stxPaidHash("SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-trading-v2",7,10000000,BURN,100000,BURN));
console.log("expected live    : 069facffc2b2fb7518fc78b52585a7022c6aa3263c13bc5aeb4c1c7e41a9d1f0");
