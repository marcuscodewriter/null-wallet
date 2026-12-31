const {
  Connection,
  PublicKey,
  TransactionMessage,
  VersionedTransaction,
  ComputeBudgetProgram,
  VersionedMessage,
  SystemProgram,
} = require('@solana/web3.js');
const {
  createRpc,
  LightSystemProgram,
  selectStateTreeInfo,
  featureFlags,
  TreeType,
  batchMerkleTree1, batchMerkleTree2, batchMerkleTree3, batchMerkleTree4, batchMerkleTree5,
  batchQueue1, batchQueue2, batchQueue3, batchQueue4, batchQueue5,
  batchCpiContext1, batchCpiContext2, batchCpiContext3, batchCpiContext4, batchCpiContext5,
} = require('@lightprotocol/stateless.js');
const {
  CompressedTokenProgram,
  getSplInterfaceInfos,
  selectSplInterfaceInfo,
  selectSplInterfaceInfosForDecompression
} = require('@lightprotocol/compressed-token');

const V2_STATE_TREES = [
  [batchMerkleTree1, batchQueue1, batchCpiContext1],
  [batchMerkleTree2, batchQueue2, batchCpiContext2],
  [batchMerkleTree3, batchQueue3, batchCpiContext3],
  [batchMerkleTree4, batchQueue4, batchCpiContext4],
  [batchMerkleTree5, batchQueue5, batchCpiContext5],
].map(([tree, queue, cpi]) => ({
  tree: new PublicKey(tree),
  queue: new PublicKey(queue),
  cpiContext: new PublicKey(cpi),
  treeType: TreeType.StateV2,
  nextTreeInfo: null,
}));

function patchConnectionV2Trees(conn) {
  const origGetStateTreeInfos = conn.getStateTreeInfos.bind(conn);
  conn.getStateTreeInfos = async function(...args) {
    const trees = await origGetStateTreeInfos(...args);
    return [...trees, ...V2_STATE_TREES];
  };
  return conn;
}

const V2_TREE_KEYS_SET = new Set(V2_STATE_TREES.map(t => t.tree.toBase58()));

function detectInstructionVersion(opts) {
  const accounts = opts.inputCompressedTokenAccounts || opts.inputCompressedAccounts || [];
  if (accounts.length > 0) {
    const hasV2 = accounts.some(a => {
      const ti = a.compressedAccount?.treeInfo ?? a.treeInfo;
      if (ti?.treeType === TreeType.StateV2) return true;
      const key = ti?.tree?.toBase58?.();
      return key ? V2_TREE_KEYS_SET.has(key) : false;
    });
    return hasV2 ? "V2" : "V1";
  }
  const outputTree = opts.outputStateTreeInfo;
  if (outputTree) {
    if (outputTree.treeType === TreeType.StateV2) return "V2";
    if (outputTree.treeType === TreeType.StateV1) return "V1";
    const key = outputTree.tree?.toBase58?.();
    if (key) return V2_TREE_KEYS_SET.has(key) ? "V2" : "V1";
  }
  return "V2";
}

for (const [cls, methods] of [
  [CompressedTokenProgram, ['compress', 'decompress', 'transfer']],
  [LightSystemProgram, ['compress', 'decompress', 'transfer']],
]) {
  for (const method of methods) {
    if (typeof cls[method] !== 'function') continue;
    const original = cls[method].bind(cls);
    cls[method] = async function(opts) {
      featureFlags.version = detectInstructionVersion(opts);
      try { return await original(opts); }
      finally { featureFlags.version = "V2"; }
    };
  }
}

const {
  getAssociatedTokenAddress,
  createAssociatedTokenAccountInstruction,
  createTransferCheckedInstruction,
  TOKEN_PROGRAM_ID,
  TOKEN_2022_PROGRAM_ID,
} = require('@solana/spl-token');
const BN = require('bn.js');

const GASLESS_OPERATOR_PUBLIC_KEY = new PublicKey('5STUuhrL8kJ4up9spEY39VJ6ibQCFrg8x8cRV5UeEcfv');

// internal state — set via init() from Dart, which passes the RPC URL at runtime
let _rpcUrl = window.__NULLWALLET_RPC_URL__ || '';
let connection = _rpcUrl ? new Connection(_rpcUrl, 'confirmed') : null;
let lightRpc = _rpcUrl ? patchConnectionV2Trees(createRpc(_rpcUrl, _rpcUrl, _rpcUrl, 'confirmed')) : null;

// Initialize Connection with RPC URL injected from Dart env config
async function init(args) {
  const rpcUrl = typeof args === 'string' ? args : (args && args.rpcUrl) || _rpcUrl;
  console.log("JS: Initializing with RPC: " + (rpcUrl ? rpcUrl.substring(0, 40) + '...' : 'MISSING'));
  try {
    if (!rpcUrl) {
      return { error: 'No RPC URL provided' };
    }
    _rpcUrl = rpcUrl;
    connection = new Connection(rpcUrl, 'confirmed');
    lightRpc = patchConnectionV2Trees(createRpc(rpcUrl, rpcUrl, rpcUrl, 'confirmed'));
    console.log("JS: Connection established.");
    return { success: true };
  } catch (e) {
    console.error("JS Init Error:", e);
    return { error: e.message };
  }
}

// Build Shield Transaction
async function buildShieldTx(args) {
  console.log("JS: buildShieldTx called", args);
  try {
    const { walletAddress, tokenMint, amount } = args;
    const payer = new PublicKey(walletAddress);
    const recipient = new PublicKey(args.recipient ?? walletAddress);
    const mint = new PublicKey(tokenMint);
    const amountBN = new BN(amount);

    console.log("JS: Payer:", payer.toBase58());
    console.log("JS: Recipient:", recipient.toBase58());
    console.log("JS: Mint:", mint.toBase58());
    console.log("JS: Amount:", amountBN.toString());

    const isSol = mint.equals(new PublicKey('So11111111111111111111111111111111111111112'));

    // Get source account (if not SOL)
    let sourceTokenAccount;
    let destinationTokenAccount;
    let mintInfo;
    let programId;

    if (!isSol) {
      console.log("JS: Fetching mint info...");
      mintInfo = await connection.getAccountInfo(mint);
      programId = mintInfo.owner;
      console.log('programId', programId.toString())
      sourceTokenAccount = await getAssociatedTokenAddress(mint, payer, false, programId);
      console.log('sourceTokenAccount', sourceTokenAccount.toBase58())
      destinationTokenAccount = payer.toBase58() === recipient.toBase58() ? sourceTokenAccount : await getAssociatedTokenAddress(mint, recipient, false, programId);
      console.log('destinationTokenAccount', destinationTokenAccount.toBase58())
    }

    const instructions = [
      ComputeBudgetProgram.setComputeUnitLimit({ units: 1_400_000 }),
      ComputeBudgetProgram.setComputeUnitPrice({ microLamports: 10000 }),
    ];

    let splInfos;
    if (!isSol) {
      console.log("JS: Resolving SPL interface...");
      splInfos = await getSplInterfaceInfos(lightRpc, mint);
      const exists = splInfos.some((i) => i.isInitialized);

      if (!exists) {
        console.log("JS: Creating SPL interface...");
        const createSplInterfaceIx = await CompressedTokenProgram.createSplInterface({
          feePayer: payer,
          mint: mint,
          tokenProgramId: mintInfo.owner
        });
        instructions.push(createSplInterfaceIx);
      }
      console.log("JS: SPL interface resolved.");
    }

    console.log("JS: Fetching state trees...");
    const activeStateTrees = await lightRpc.getStateTreeInfos();
    const tree = selectStateTreeInfo(activeStateTrees, TreeType.StateV2);
    console.log("JS: State tree selected:", tree.tree.toBase58());

    const isOperator = payer.equals(GASLESS_OPERATOR_PUBLIC_KEY);
    const feeAmount = isOperator ? new BN(0) : amountBN.div(new BN(1000));
    const compressAmount = amountBN.sub(feeAmount);

    console.log("JS: Fee:", feeAmount.toString(), "Compress:", compressAmount.toString(), "Operator:", isOperator);

    if (feeAmount.gt(new BN(0))) {
      if (isSol) {
        instructions.push(
          SystemProgram.transfer({
            fromPubkey: payer,
            toPubkey: GASLESS_OPERATOR_PUBLIC_KEY,
            lamports: BigInt(feeAmount.toString()),
          })
        );
      } else {
        const isToken2022 = programId.equals(TOKEN_2022_PROGRAM_ID);
        const operatorAta = await getAssociatedTokenAddress(mint, GASLESS_OPERATOR_PUBLIC_KEY, true, programId);
        const ataInfo = await connection.getAccountInfo(operatorAta);
        if (!ataInfo) {
          instructions.push(createAssociatedTokenAccountInstruction(
            payer, operatorAta, GASLESS_OPERATOR_PUBLIC_KEY, mint, programId
          ));
        }
        const decimals = (await connection.getParsedAccountInfo(mint)).value?.data?.parsed?.info?.decimals ?? 0;
        instructions.push(createTransferCheckedInstruction(
          sourceTokenAccount, mint, operatorAta, payer,
          BigInt(feeAmount.toString()), decimals, [],
          isToken2022 ? TOKEN_2022_PROGRAM_ID : TOKEN_PROGRAM_ID
        ));
      }
    }

    const compressIx = await (isSol
      ? LightSystemProgram.compress({
        payer: payer,
        toAddress: recipient,
        lamports: compressAmount,
        outputStateTreeInfo: tree,
      })
      : CompressedTokenProgram.compress({
        payer: payer,
        owner: payer,
        source: sourceTokenAccount,
        toAddress: recipient,
        amount: compressAmount,
        mint: mint,
        outputStateTreeInfo: tree,
        tokenPoolInfo: selectSplInterfaceInfo(splInfos),
      })
    );

    instructions.push(compressIx);

    const adlResult = await lightRpc.getAddressLookupTable(new PublicKey('9NYFyEqPkyXUhkerbGHXUXkvb4qpzeEdHuGpgbgpH1NJ'), { commitment: 'processed' });
    const adl = adlResult.value;

    const { blockhash } = await connection.getLatestBlockhash();
    const messageV0 = new TransactionMessage({
      payerKey: payer,
      recentBlockhash: blockhash,
      instructions: instructions
    }).compileToV0Message([adl]);

    const serializedMessage = Buffer.from(messageV0.serialize()).toString('base64');

    console.log("JS: Shield Tx Built successfully.");
    return { message: serializedMessage };
  } catch (e) {
    console.error("JS buildShieldTx Error:", e);
    return { error: e.message };
  }
}

// Build Reveal Transactions
async function buildRevealTxs(args) {
  try {
    const { publicKey, amount, mintAddress } = args;
    const owner = new PublicKey(publicKey);
    const recipient = new PublicKey(args.recipient ?? publicKey);
    const mint = new PublicKey(mintAddress);
    const amountBN = new BN(amount);
    const isSol = mint.equals(new PublicKey('So11111111111111111111111111111111111111112'));

    console.log("JS: buildRevealTxs variables parsed");
    console.log("JS: Owner: " + owner.toBase58());
    console.log("JS: Recipient: " + recipient.toBase58());
    console.log("JS: Mint: " + mint.toBase58());
    console.log("JS: Amount: " + amountBN.toString());
    console.log("JS: isSol: " + isSol);

    let compressedAccounts;
    if (isSol) {
      console.log("JS: Fetching compressed SOL accounts...");
      compressedAccounts = await lightRpc.getCompressedAccountsByOwner(owner);
    } else {
      console.log("JS: Fetching compressed Token accounts...");
      compressedAccounts = await lightRpc.getCompressedTokenAccountsByOwner(owner, { mint });
    }
    console.log("JS: Compressed accounts fetched. Count: " + (compressedAccounts.items?.length || 0));

    const items = compressedAccounts.items || [];
    const sortedAccounts = items.sort((a, b) => {
      const amountA = isSol ? a.lamports : a.parsed.amount;
      const amountB = isSol ? b.lamports : b.parsed.amount;
      return new BN(amountB).sub(new BN(amountA)).toNumber();
    });

    const selectedInputs = [];
    let currentSum = new BN(0);
    for (const acc of sortedAccounts) {
      if (currentSum.gte(amountBN)) break;
      const val = isSol ? acc.lamports : acc.parsed.amount;
      console.log("JS: Selecting account with value: " + val, acc);
      selectedInputs.push(acc);
      currentSum = currentSum.add(new BN(val));
    }
    console.log("JS: Selection complete. Selected count: " + selectedInputs.length + ", Sum: " + currentSum.toString());

    if (currentSum.lt(amountBN)) {
      return { error: 'Insufficient compressed balance' };
    }

    const v1 = [], v2 = [];
    for (const a of selectedInputs) {
      const ti = a.treeInfo || a.compressedAccount?.treeInfo;
      const k = ti?.tree?.toBase58?.();
      (ti?.treeType === TreeType.StateV2 || (k && V2_TREE_KEYS_SET.has(k)) ? v2 : v1).push(a);
    }
    const sizes = [8, 4, 2, 1];
    const chunk = (arr) => { const r = []; let t = [...arr]; while (t.length) { const s = sizes.find(x => t.length >= x) || 1; r.push(t.splice(0, s)); } return r; };
    const batches = [...chunk(v1), ...chunk(v2)];
    console.log("JS: Batched inputs. Number of batches: " + batches.length + " (v1=" + v1.length + " v2=" + v2.length + ")");

    let destinationTokenAccount;
    const allInstructions = [];
    const _splInterfaceInfos = await getSplInterfaceInfos(lightRpc, mint);
    console.log("JS: SPL interface infos fetched. Count: " + _splInterfaceInfos.length);
    const tokenPoolInfos = selectSplInterfaceInfosForDecompression(
      _splInterfaceInfos,
      amountBN
    );
    console.log("JS: Selected SPL interface infos. Count: " + tokenPoolInfos.length);

    if (!isSol) {
      const mintInfo = await connection.getAccountInfo(mint);
      destinationTokenAccount = await getAssociatedTokenAddress(mint, recipient ?? owner, false, mintInfo.owner);

      const accountInfo = await connection.getAccountInfo(destinationTokenAccount);
      if (!accountInfo) {
        allInstructions.push(createAssociatedTokenAccountInstruction(
          owner, destinationTokenAccount, recipient ?? owner, mint, mintInfo.owner
        ));
      }

    } else {
      destinationTokenAccount = recipient;
    }
    console.log("JS: Destination resolved: " + destinationTokenAccount.toBase58());

    const unsignedTxs = [];

    // Pre-calculate per-batch decompress amounts
    let remaining = amountBN.clone();
    const batchAmounts = batches.map(batch => {
      const total = batch.reduce((sum, acc) => {
        const val = isSol ? acc.lamports : acc.parsed.amount;
        return sum.add(new BN(val));
      }, new BN(0));
      const amt = remaining.lt(total) ? remaining.clone() : total;
      remaining = remaining.sub(amt);
      return amt;
    });

    // Fetch all proofs in parallel
    console.log("JS: Fetching " + batches.length + " proofs in parallel...");
    const proofs = await Promise.all(batches.map((batch) => {
      const inputHashes = batch.map((account) => ({
        hash: account.hash ?? account.compressedAccount.hash,
        tree: account.treeInfo?.tree ?? account.compressedAccount.treeInfo?.tree,
        queue: account.treeInfo?.queue ?? account.compressedAccount.treeInfo?.queue,
      }));
      return lightRpc.getValidityProofV0(inputHashes);
    }));
    console.log("JS: All proofs fetched.");

    // Build instructions from proofs
    for (let i = 0; i < batches.length; i++) {
      const batch = batches[i];
      const proof = proofs[i];
      const decompressAmount = batchAmounts[i];

      const decompressParams = isSol
        ? {
          payer: owner,
          inputCompressedAccounts: batch,
          toAddress: recipient,
          lamports: decompressAmount,
          recentInputStateRootIndices: proof.rootIndices,
          recentValidityProof: proof.compressedProof,
        }
        : {
          payer: owner,
          inputCompressedTokenAccounts: batch,
          toAddress: destinationTokenAccount,
          amount: decompressAmount,
          recentInputStateRootIndices: proof.rootIndices,
          recentValidityProof: proof.compressedProof,
          mint: mint,
          tokenPoolInfos: tokenPoolInfos
        };

      const decompressIx = await (isSol
        ? LightSystemProgram.decompress(decompressParams)
        : CompressedTokenProgram.decompress(decompressParams)
      );
      allInstructions.push(decompressIx);
    }

    const { blockhash } = await connection.getLatestBlockhash();

    let currentInstructions = [
      ComputeBudgetProgram.setComputeUnitLimit({ units: 1_400_000 }),
      ComputeBudgetProgram.setComputeUnitPrice({ microLamports: 10000 })
    ];

    const adlResult = await lightRpc.getAddressLookupTable(new PublicKey('9NYFyEqPkyXUhkerbGHXUXkvb4qpzeEdHuGpgbgpH1NJ'), { commitment: 'processed' });
    const adl = adlResult.value;

    for (const instruction of allInstructions) {
      try {
        currentInstructions.push(instruction);

        const tx = new TransactionMessage({
          payerKey: owner,
          recentBlockhash: blockhash,
          instructions: currentInstructions
        }).compileToV0Message([adl]);

        console.log("JS: (build reveal txs) Serializing tx. w instruction length: " + currentInstructions.length);
        const txLength = tx.serialize().length;
        console.log("JS: Transaction length: " + txLength);
        if (txLength > 1232) {
          throw new Error("Transaction too large");
        }
      } catch (error) {
        console.log("JS: Error serializing tx message: " + error);
        currentInstructions.pop();

        const messageV0 = new TransactionMessage({
          payerKey: owner,
          recentBlockhash: blockhash,
          instructions: currentInstructions
        }).compileToV0Message([adl]);

        console.log("JS: Compiled tx message.");

        const serializedMessage = messageV0.serialize();

        console.log("JS: Serializing tx message.");

        const serializedMessage64 = Buffer.from(serializedMessage).toString('base64');
        unsignedTxs.push(serializedMessage64);

        currentInstructions = [
          ComputeBudgetProgram.setComputeUnitLimit({ units: 1_400_000 }),
          ComputeBudgetProgram.setComputeUnitPrice({ microLamports: 10000 }),
          instruction
        ]
      }
    }

    if (currentInstructions.length > 2) {
      // const tx = new Transaction().add(...currentInstructions);
      // tx.recentBlockhash = blockhash;
      // tx.feePayer = owner;
      // unsignedTxs.push(tx);

      const messageV0 = new TransactionMessage({
        payerKey: owner,
        recentBlockhash: blockhash,
        instructions: currentInstructions
      }).compileToV0Message([adl]);

      console.log("JS: Compiled tx message.");

      const serializedMessage = messageV0.serialize();

      console.log("JS: Serializing tx message.");

      const serializedMessage64 = Buffer.from(serializedMessage).toString('base64');
      unsignedTxs.push(serializedMessage64);
    }

    return { messages: unsignedTxs };

  } catch (e) {
    console.error("JS buildRevealTxs Error:", e);
    return { error: e.message };
  }
}
// Shared logic for Private Transfer and Swap
async function _buildPrivateTx(args, targetAddress) {
  try {
    const { publicKey, amount, mintAddress, decimals } = args;
    const owner = new PublicKey(publicKey);
    const mint = new PublicKey(mintAddress);
    const amountBN = new BN(amount); // Amount in smallest unit
    const recipient = new PublicKey(targetAddress);
    const isSol = mint.equals(new PublicKey('So11111111111111111111111111111111111111112'));

    console.log(`JS: Building Private Tx. Owner: ${owner}, Amount: ${amountBN}, Mint: ${mint}, Target: ${recipient}, IsSol: ${isSol}`);

    // Fetch compressed accounts
    let compressedAccounts;
    if (isSol) {
      compressedAccounts = await lightRpc.getCompressedAccountsByOwner(owner);
    } else {
      compressedAccounts = await lightRpc.getCompressedTokenAccountsByOwner(owner, { mint });
    }

    const items = compressedAccounts.items || [];
    // Sort descending by amount
    const sortedAccounts = items.sort((a, b) => {
      const amountA = isSol ? a.lamports : a.parsed.amount;
      const amountB = isSol ? b.lamports : b.parsed.amount;
      return new BN(amountB).sub(new BN(amountA)).toNumber();
    });

    let selectedInputs = [];
    let compressedBalance = new BN(0);

    // Select inputs to cover amount
    for (const acc of sortedAccounts) {
      if (compressedBalance.gte(amountBN)) break;
      const val = isSol ? acc.lamports : acc.parsed.amount;
      selectedInputs.push(acc);
      compressedBalance = compressedBalance.add(new BN(val));
    }

    console.log(`JS: Selected ${selectedInputs.length} inputs. Compressed Balance: ${compressedBalance.toString()}`);

    // Array to hold transaction messages
    let transactionMessages = [];
    let allInstructions = [];

    // If compressed balance is insufficient, we need to compress from public balance (Shield)
    let transferPublic = new BN(0);

    if (compressedBalance.lt(amountBN)) {
      console.log("JS: Insufficient private balance. Compressing from public...");
      const activeStateTrees = await lightRpc.getStateTreeInfos();
      const tree = selectStateTreeInfo(activeStateTrees, TreeType.StateV2);

      transferPublic = amountBN.sub(compressedBalance);

      // Calculate fee: 0.1% of transferPublic if payer is not operator (which it isn't)
      // React code: Math.floor(transferPublic * 0.001)
      const feeAmount = recipient.equals(GASLESS_OPERATOR_PUBLIC_KEY) ? new BN(0) : transferPublic.div(new BN(1000)); // 0.1%

      if (isSol) {
        // Compress SOL
        // Amount to compress = transferPublic - fee
        const compressAmount = transferPublic.sub(feeAmount);

        const transferTx = await LightSystemProgram.compress({
          payer: owner,
          toAddress: recipient, // For Swap, this is Operator. For Transfer, this is Recipient. 
          // Wait, logic check: In React, for Transfer it creates a NEW compressed account for the recipient.
          // For Swap (target=Operator), it creates a compressed account for operator.
          // YES.
          lamports: compressAmount,
          outputStateTreeInfo: tree,
        });

        allInstructions.push(transferTx);

        // Transfer fee (Public -> Operator)
        if (feeAmount.gt(new BN(0))) {
          // allInstructions.push(
          //   SystemProgram.transfer({
          //     fromPubkey: owner,
          //     toPubkey: GASLESS_OPERATOR_PUBLIC_KEY,
          //     lamports: BigInt(feeAmount.toString())
          //   })
          // );

          allInstructions.push(
            await LightSystemProgram.compress({
              payer: owner,
              toAddress: GASLESS_OPERATOR_PUBLIC_KEY,
              lamports: new BN(feeAmount.toString()),
              outputStateTreeInfo: tree,
            })
          );
        }
      } else {
        // Compress SPL Token
        const mintInfo = await connection.getAccountInfo(mint);
        const programId = mintInfo.owner;

        const sourceTokenAccount = await getAssociatedTokenAddress(mint, owner, false, programId);

        const splInfos = await getSplInterfaceInfos(lightRpc, mint);
        const splExists = splInfos.some((i) => i.isInitialized);

        if (!splExists) {
          const createSplInterfaceIx = await CompressedTokenProgram.createSplInterface({
            feePayer: owner,
            mint: mint,
            tokenProgramId: programId,
          });
          allInstructions.push(createSplInterfaceIx);
        }

        const compressAmount = transferPublic.sub(feeAmount);

        const compressIx = await CompressedTokenProgram.compress({
          payer: owner,
          owner: owner,
          source: sourceTokenAccount,
          toAddress: [recipient, GASLESS_OPERATOR_PUBLIC_KEY],
          amount: [compressAmount, feeAmount],
          mint: mint,
          outputStateTreeInfo: tree,
          tokenPoolInfo: selectSplInterfaceInfo(splInfos),
        });

        allInstructions.push(compressIx);

        // Transfer Fee (Public SPL -> Operator ATA)
        // if (feeAmount.gt(new BN(0))) {
        //   // We need Operator's ATA. React code calls API to get/create it. 
        //   // "response = await axios.post ... /getOrCreateAssociatedTokenAccount"
        //   // Since we are in JS offline, we can't easily call that if it creates it.
        //   // BUT we can perform `getAssociatedTokenAddress` locally.
        //   // If it doesn't exist, we must create it? 
        //   // The React code assumes the API handles it.
        //   // Simplification: Assume Operator ATA exists or we just derive it and try to transfer.
        //   // If it fails, that's an issue.
        //   // Ideally, the USER's operator should have ATAs set up.

        //   const destinationTokenAccount = await getAssociatedTokenAddress(mint, GASLESS_OPERATOR_PUBLIC_KEY, true, programId);

        //   // Check if exists?
        //   // Skipping check for now to avoid complexity, assuming Operator is set up.

        //   const transferInstruction = createTransferCheckedInstruction(
        //     sourceTokenAccount,
        //     mint,
        //     destinationTokenAccount,
        //     owner,
        //     BigInt(feeAmount.toString()),
        //     decimals,
        //     [],
        //     programId
        //   );
        //   allInstructions.push(transferInstruction);
        // }
      }
    }

    // Process Inputs for Private Transfer
    // React Logic: "Split accounts into valid batch sizes"
    // "remainingAmount" = amount - transferPublic (the part covered by private inputs)
    let remainingAmount = amountBN.sub(transferPublic);

    console.log("Remaining Amount: ", remainingAmount);
    console.log("Selected Inputs: ", selectedInputs);

    const xv1 = [], xv2 = [];
    for (const a of selectedInputs) {
      const ti = a.treeInfo || a.compressedAccount?.treeInfo;
      const k = ti?.tree?.toBase58?.();
      (ti?.treeType === TreeType.StateV2 || (k && V2_TREE_KEYS_SET.has(k)) ? xv2 : xv1).push(a);
    }
    const xsizes = [8, 4, 2, 1];
    const xchunk = (arr) => { const r = []; let t = [...arr]; while (t.length) { const s = xsizes.find(x => t.length >= x) || 1; r.push(t.splice(0, s)); } return r; };
    let batches = [...xchunk(xv1), ...xchunk(xv2)];

    console.log("Batches: ", batches.length);

    // Pre-calculate per-batch transfer amounts
    let rem = remainingAmount.clone();
    const batchTransferAmounts = batches.map(batch => {
      const batchSum = batch.reduce((sum, acc) => {
        const val = isSol ? acc.lamports : acc.parsed.amount;
        return sum.add(new BN(val));
      }, new BN(0));
      const amt = rem.lt(batchSum) ? rem.clone() : batchSum;
      rem = rem.sub(amt);
      return amt;
    });

    // Fetch all proofs in parallel
    console.log("JS: Fetching " + batches.length + " transfer proofs in parallel...");
    const transferProofs = await Promise.all(batches.map(batch => {
      const inputHashes = batch.map((account) => ({
        hash: account.hash ?? account.compressedAccount.hash,
        tree: account.treeInfo?.tree ?? account.compressedAccount.treeInfo?.tree,
        queue: account.treeInfo?.queue ?? account.compressedAccount.treeInfo?.queue,
      }));
      return lightRpc.getValidityProofV0(inputHashes);
    }));
    console.log("JS: All transfer proofs fetched.");

    for (let bi = 0; bi < batches.length; bi++) {
      const batch = batches[bi];
      const proof = transferProofs[bi];
      const transferAmount = batchTransferAmounts[bi];

      const transferIx = await (isSol
        ? LightSystemProgram.transfer({
          payer: owner,
          inputCompressedAccounts: batch,
          toAddress: recipient,
          lamports: transferAmount,
          recentInputStateRootIndices: proof.rootIndices,
          recentValidityProof: proof.compressedProof,
        })
        : CompressedTokenProgram.transfer({
          payer: owner,
          inputCompressedTokenAccounts: batch,
          toAddress: recipient,
          amount: transferAmount,
          recentInputStateRootIndices: proof.rootIndices,
          recentValidityProof: proof.compressedProof,
        })
      );

      allInstructions.push(transferIx);
    }

    const { blockhash } = await connection.getLatestBlockhash();

    const adlResult = await lightRpc.getAddressLookupTable(new PublicKey('9NYFyEqPkyXUhkerbGHXUXkvb4qpzeEdHuGpgbgpH1NJ'), { commitment: 'processed' });
    const adl = adlResult.value;

    let currentInstructions = [
      ComputeBudgetProgram.setComputeUnitLimit({ units: 1_400_000 }),
      ComputeBudgetProgram.setComputeUnitPrice({ microLamports: 10000 })
    ]

    for (const instruction of allInstructions) {
      try {
        currentInstructions.push(instruction);

        const tx = new TransactionMessage({
          payerKey: owner,
          recentBlockhash: blockhash,
          instructions: currentInstructions
        }).compileToV0Message([adl]);

        console.log('JS: Getting TX Length for instruction length: ' + currentInstructions.length);
        const txLength = tx.serialize().length;
        console.log("JS: Transaction length: " + txLength);
        if (txLength > 1232) {
          throw new Error("Transaction too large");
        }
      } catch (error) {
        currentInstructions.pop();

        // const tx = new Transaction().add(...currentInstructions);
        // tx.recentBlockhash = blockhash;
        // tx.feePayer = owner;
        // unsignedTxs.push(tx);

        const messageV0 = new TransactionMessage({
          payerKey: owner,
          recentBlockhash: blockhash,
          instructions: currentInstructions
        }).compileToV0Message([adl]);

        console.log("JS: Compiled tx message.");

        const serializedMessage = messageV0.serialize();

        console.log("JS: Serializing tx message.");

        const serializedMessage64 = Buffer.from(serializedMessage).toString('base64');
        transactionMessages.push(serializedMessage64);

        currentInstructions = [
          ComputeBudgetProgram.setComputeUnitLimit({ units: 1_400_000 }),
          ComputeBudgetProgram.setComputeUnitPrice({ microLamports: 10000 }),
          instruction
        ]
      }
    }

    if (currentInstructions.length > 2) {
      // const tx = new Transaction().add(...currentInstructions);
      // tx.recentBlockhash = blockhash;
      // tx.feePayer = owner;
      // unsignedTxs.push(tx);

      const messageV0 = new TransactionMessage({
        payerKey: owner,
        recentBlockhash: blockhash,
        instructions: currentInstructions
      }).compileToV0Message([adl]);

      console.log("JS: Compiled tx message.");

      const serializedMessage = messageV0.serialize();

      console.log("JS: Serializing tx message.");

      const serializedMessage64 = Buffer.from(serializedMessage).toString('base64');
      transactionMessages.push(serializedMessage64);
    }

    transactionMessages = transactionMessages.map((message) => {
      const vMessage = Buffer.from(message, 'base64');
      const deserializedMessage = VersionedMessage.deserialize(vMessage);
      const transaction = new VersionedTransaction(deserializedMessage);
      return Buffer.from(transaction.serialize()).toString('base64');
    });

    console.log("JS _buildPrivateTx Success:", transactionMessages);

    return { messages: transactionMessages };

  } catch (e) {
    console.error("JS _buildPrivateTx Error:", e);
    return { error: e.message };
  }
}

async function buildPrivateTransferTxs(args) {
  const { recipientAddress } = args;
  return await _buildPrivateTx(args, recipientAddress);
}

async function buildPrivateSwapTxs(args) {
  // For Swap, we transfer assets to the Gasless Operator (Swap Service)
  return await _buildPrivateTx(args, GASLESS_OPERATOR_PUBLIC_KEY.toBase58());
}

// Helper: Sleep
const sleep = (ms) => new Promise(resolve => setTimeout(resolve, ms));

async function sendAndConfirmFast(connection, transaction) {
  const rawTransaction = transaction.serialize();
  const signature = await connection.sendRawTransaction(rawTransaction, {
    skipPreflight: true,
    maxRetries: 5,
  });
  console.log(`JS: Sent tx: ${signature}`);
  return signature;
}

async function confirmSignatures(connection, signatures, timeout = 20000) {
  const start = Date.now();
  const pending = new Set(signatures);

  while (pending.size > 0 && (Date.now() - start) < timeout) {
    const statuses = await connection.getSignatureStatuses([...pending]);
    for (let i = 0; i < statuses.value.length; i++) {
      const sig = [...pending][i];
      const s = statuses.value[i];
      if (s && (s.confirmationStatus === 'processed' || s.confirmationStatus === 'confirmed' || s.confirmationStatus === 'finalized')) {
        if (s.err) throw new Error(`Transaction ${sig} failed: ${JSON.stringify(s.err)}`);
        console.log(`JS: Confirmed ${sig} (${s.confirmationStatus})`);
        pending.delete(sig);
      }
    }
    if (pending.size > 0) await sleep(500);
  }
  if (pending.size > 0) {
    console.log(`JS: ${pending.size} tx(s) unconfirmed after ${timeout / 1000}s, may still land`);
  }
  return [...signatures];
}

async function createAndBroadcast(args) {
  try {
    const { messages, signatures } = args;

    if (messages.length !== signatures.length) {
      throw new Error("Messages and signatures length mismatch");
    }

    const preparedTransactions = messages.map((msgBase64, i) => {
      const messageBytes = Buffer.from(msgBase64, 'base64');
      const message = VersionedMessage.deserialize(messageBytes);
      const transaction = new VersionedTransaction(message);
      const signatureBytes = Buffer.from(signatures[i], 'base64');
      transaction.addSignature(message.staticAccountKeys[0], signatureBytes);
      return transaction;
    });

    console.log(`JS: Sending ${preparedTransactions.length} tx(s) in parallel...`);
    const txSignatures = await Promise.all(
      preparedTransactions.map(tx => sendAndConfirmFast(connection, tx))
    );

    console.log(`JS: All sent, confirming...`);
    await confirmSignatures(connection, txSignatures, 30000);

    return { signatures: txSignatures };
  } catch (e) {
    console.error("JS createAndBroadcast Error:", e);
    return { error: e.message };
  }
}

async function broadcast(args) {
  try {
    const { transactions } = args;

    const deserialized = transactions.map(txBase64 => {
      const txBytes = Buffer.from(txBase64, 'base64');
      return VersionedTransaction.deserialize(txBytes);
    });

    console.log(`JS: Broadcasting ${deserialized.length} tx(s) in parallel...`);
    const signatures = await Promise.all(
      deserialized.map(tx => sendAndConfirmFast(connection, tx))
    );

    console.log(`JS: All sent, confirming...`);
    await confirmSignatures(connection, signatures, 30000);

    return { signatures };
  } catch (e) {
    console.error("JS broadcast Error:", e);
    return { error: e.message };
  }
}

// Extract Message from Transaction
async function extractMessage(args) {
  try {
    const { transaction } = args; // base64
    const txBytes = Buffer.from(transaction, 'base64');
    const tx = VersionedTransaction.deserialize(txBytes);
    const msgBytes = tx.message.serialize();
    return { message: Buffer.from(msgBytes).toString('base64') };
  } catch (e) {
    console.error("JS extractMessage Error:", e);
    return { error: e.message };
  }
}

// Decode Transaction for UI
async function decodeTransaction(args) {
  try {
    const { transaction } = args; // base64
    const txBytes = Buffer.from(transaction, 'base64');
    let tx;
    try {
      tx = VersionedTransaction.deserialize(txBytes);
    } catch (e) {
      // Try legacy
      // For legacy, we might need Transaction.from?
      // But VersionedTransaction should handle everything compiled to message?
      // Let's assume VersionedTransaction works for now as it handles legacy messages too usually.
      throw e;
    }

    const message = tx.message;
    const staticAccountKeys = message.staticAccountKeys.map(k => k.toBase58());
    const compiledInstructions = message.compiledInstructions;

    // Attempt to map Program IDs
    const instructions = compiledInstructions.map(ix => {
      const programIdIndex = ix.programIdIndex;
      let programId = "";
      if (programIdIndex < staticAccountKeys.length) {
        programId = staticAccountKeys[programIdIndex];
      }

      // Basic Program ID Mapping
      let programLabel = "Unknown Program";
      if (programId === '11111111111111111111111111111111') programLabel = "System Program";
      else if (programId === 'TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA') programLabel = "SPL Token";
      else if (programId === 'ToKLxUEqhMoQV0dCttS1d68fDulfaJ8X0w20d2d8') programLabel = "SPL Token 2022";
      else if (programId === 'JUP4Fb2cqiRUcaTHdrPC8h2gNsA2ETXiPDD33WcGuJB') programLabel = "Jupiter V4";
      else if (programId === 'JUP6LkbZbjS1jKKwapdHNy74zcZ3tLUZoi5QNyVTaV4') programLabel = "Jupiter V6";
      else if (programId === 'ComputeBudget111111111111111111111111111111') programLabel = "Compute Budget";
      else if (programId === 'Memo1UhkJRfx4q6q5hGr3upj8qP5gX4Kbbp41k5wj9') programLabel = "Memo";

      return {
        programId: programId,
        label: programLabel,
        data: Buffer.from(ix.data).toString('base64'), // Send base64 data to Dart if needed
        dataHex: Buffer.from(ix.data).toString('hex')
      };
    });

    // Estimate fee payer
    // Payer is staticAccountKeys[0] usually
    const payer = staticAccountKeys.length > 0 ? staticAccountKeys[0] : "Unknown";

    return {
      payer: payer,
      instructions: instructions,
      numInstructions: instructions.length,
      version: message.version
    };
  } catch (e) {
    console.error("JS decodeTransaction Error:", e);
    return { error: e.message };
  }
}

// Add Signature to Transaction
async function addSignature(args) {
  try {
    const { transaction, signature, publicKey } = args;
    const txBytes = Buffer.from(transaction, 'base64');
    const tx = VersionedTransaction.deserialize(txBytes);

    const sigBytes = Buffer.from(signature, 'base64');
    const pubkey = new PublicKey(publicKey);

    // Robustly find signer index
    const signerIndex = tx.message.staticAccountKeys.findIndex(key => key.equals(pubkey));

    if (signerIndex === -1) {
      throw new Error(`Signer ${publicKey} not found in transaction keys`);
    }

    console.log(`Signer ${publicKey} found at index ${signerIndex}`);

    // Verify is a signer
    const numSigners = tx.message.header.numRequiredSignatures;
    console.log(`Number of signers: ${numSigners}`);
    if (signerIndex >= numSigners) {
      throw new Error(`Public key ${publicKey} is present but not marked as a signer (index ${signerIndex} >= ${numSigners})`);
    }

    // Verify signature length
    if (sigBytes.length !== 64) {
      throw new Error(`Invalid signature length: ${sigBytes.length}`);
    }

    // Manually update signature slot
    tx.signatures[signerIndex] = sigBytes;

    const signedTxBytes = tx.serialize();
    console.log(`Signed transaction: ${Buffer.from(signedTxBytes).toString('base64')}`);
    return { transaction: Buffer.from(signedTxBytes).toString('base64') };
  } catch (e) {
    console.error("JS addSignature Error:", e);
    return { error: e.message };
  }
}

// Expose to window
async function bridgeCall(fnName, jsonArgs, reqId) {
  console.log(`JS Bridge Call: ${fnName} [${reqId}]`);
  try {
    const args = JSON.parse(jsonArgs);
    console.log(`JS Args parsed for ${fnName}`);
    let result;
    if (fnName === 'init') result = await init(args.rpcUrl, args.compressionRpcUrl);
    else if (fnName === 'buildShieldTx') result = await buildShieldTx(args);
    else if (fnName === 'buildRevealTxs') result = await buildRevealTxs(args);
    else if (fnName === 'createAndBroadcast') result = await createAndBroadcast(args);
    else if (fnName === 'broadcast') result = await broadcast(args);
    else if (fnName === 'extractMessage') result = await extractMessage(args);
    else if (fnName === 'addSignature') result = await addSignature(args);
    else if (fnName === 'buildPrivateTransferTxs') result = await buildPrivateTransferTxs(args);
    else if (fnName === 'buildPrivateSwapTxs') result = await buildPrivateSwapTxs(args);
    else if (fnName === 'decodeTransaction') result = await decodeTransaction(args);
    else if (fnName === 'ping') result = { pong: true };
    else throw new Error("Unknown function");

    console.log(`JS Result ready for ${fnName}, sending via channel`);

    if (window.NullWalletBridge) {
      window.NullWalletBridge.postMessage(JSON.stringify({
        reqId: reqId,
        result: result
      }));
    } else {
      console.error("NullWalletBridge not found!");
    }

    return JSON.stringify({ sent: true });
  } catch (e) {
    console.error(`JS Bridge Error in ${fnName}:`, e);
    if (window.NullWalletBridge) {
      window.NullWalletBridge.postMessage(JSON.stringify({
        reqId: reqId,
        error: e.message
      }));
    }
    return JSON.stringify({ error: e.message });
  }
}

window.nullWallet = {
  bridgeCall
};
// console.log("NullWallet JS Bridge Loaded");
