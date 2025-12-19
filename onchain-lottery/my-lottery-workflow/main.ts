import {
  cre,
  getNetwork,
  type Runtime,
  type EVMLog,
  Runner,
  bytesToHex,
  consensusMedianAggregation,
  type NodeRuntime,
  LAST_FINALIZED_BLOCK_NUMBER,
  encodeCallMsg,
  hexToBase64,
  TxStatus,
} from "@chainlink/cre-sdk";

import {
  encodeAbiParameters,
  parseAbiParameters,
  encodeFunctionData,
  decodeFunctionResult,
  zeroAddress,
  Address,
  decodeEventLog,
  parseAbi,
  bytesToString,
} from "viem";
import { Lottery } from "../contracts/abi";

import { keccak256, toHex, bytesToBigInt, decodeAbiParameters } from "viem";

type EvmConfig = {
  lotteryAddress: string;
  chainName: string;
  gasLimit: string;
};

type Config = {
  schedule: string;
  apiUrl: string;
  evms: EvmConfig[];
  gasLimit: string;
};

type MyResult = {
  data: bigint;
  txHash: string;
};

const eventAbi = parseAbi([
  "event RoundComplete(address[4] players, uint256 roundId)",
]);

// Callback function that runs when an event log is detected
const onLogTrigger = (runtime: Runtime<Config>, log: EVMLog): string => {
  const randomValue = runtime
    .runInNodeMode(fetchMathResult, consensusMedianAggregation())()
    .result();

  runtime.log(`Successfully fetched random number: ${Number(randomValue)}`);

  const data = bytesToHex(log.data);
  const topics = log.topics.map((t) => bytesToHex(t)) as [
    `0x${string}`,
    ...`0x${string}`[],
  ];

  const decodedLog = decodeEventLog({
    abi: eventAbi,
    data: data,
    topics: topics,
  });

  const evmConfig = runtime.config.evms[0];

  const network = getNetwork({
    chainFamily: "evm",
    chainSelectorName: evmConfig.chainName,
    isTestnet: true,
  });
  if (!network) {
    throw new Error(`Unknown chain name: ${evmConfig.chainName}`);
  }

  const evmClient = new cre.capabilities.EVMClient(
    network.chainSelector.selector,
  );

  const reportData = encodeAbiParameters(
    parseAbiParameters(
      "address[4] players, uint8 winnerIndex, uint256 roundId",
    ),
    [decodedLog.args.players, Number(randomValue), decodedLog.args.roundId],
  );

  const reportResponse = runtime
    .report({
      encodedPayload: hexToBase64(reportData),
      encoderName: "evm",
      signingAlgo: "ecdsa",
      hashingAlgo: "keccak256",
    })
    .result();

  runtime.log(`Generated signed report`);

  const writeResult = evmClient
    .writeReport(runtime, {
      receiver: evmConfig.lotteryAddress,
      report: reportResponse,
      gasConfig: {
        gasLimit: runtime.config.gasLimit,
      },
    })
    .result();

  if (writeResult.txStatus === TxStatus.SUCCESS) {
    const txHash = bytesToHex(writeResult.txHash || new Uint8Array(32));
    runtime.log(`Transaction successful: ${txHash}`);
    return txHash;
  }

  throw new Error(`Transaction failed with status: ${writeResult.txStatus}`);
};

const fetchMathResult = (nodeRuntime: NodeRuntime): bigint => {
  const httpClient = new cre.capabilities.HTTPClient();

  const req = {
    url: nodeRuntime.config.apiUrl,
    method: "GET" as const,
  };

  const resp = httpClient.sendRequest(nodeRuntime, req).result();
  const bodyText = new TextDecoder().decode(resp.body);
  const val = BigInt(bodyText.trim());

  return val;
};

const initWorkflow = (config: Config) => {
  const network = getNetwork({
    chainFamily: "evm",
    chainSelectorName: config.evms[0].chainName,
    isTestnet: true,
  });

  if (!network) {
    throw new Error(`Network not found: ${config.evms[0].chainName}`);
  }

  const evmClient = new cre.capabilities.EVMClient(
    network.chainSelector.selector,
  );

  const RoundComplete = keccak256(toHex("RoundComplete(address[4],uint256)"));

  return [
    cre.handler(
      evmClient.logTrigger({
        addresses: [config.evms[0].lotteryAddress],
        topics: [{ values: [RoundComplete] }],
      }),
      onLogTrigger,
    ),
  ];
};

export async function main() {
  const runner = await Runner.newRunner<Config>();
  await runner.run(initWorkflow);
}

main();
