import { getSDK } from "@stacks/clarinet-sdk";
const s = await getSDK();
await s.initEmptySession({ enabled: true, api_url: "https://api.hiro.so", initial_height: 9697972, use_mainnet_wallets: true });
const INST="SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7.juice-savings-v2-instance";
for (const cmd of [
  `::mint_ft SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token.sbtc-token ${INST} 1000000`,
]) {
  try { console.log(cmd, "=>", s.executeCommand(cmd)); } catch(e){ console.log("ERR", e.message||e); }
}
try { console.log("assets:", JSON.stringify([...s.getAssetsMap().entries()].map(([k,v])=>[k,[...v.entries()]]))); } catch(e){ console.log("assets ERR", e.message||e); }
