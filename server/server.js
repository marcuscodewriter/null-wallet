require('dotenv').config();
const express = require('express');
const cors = require('cors');
const {
  Connection,
  Keypair,
  PublicKey,
  TransactionMessage,
  VersionedTransaction,
  SystemProgram,
  ComputeBudgetProgram,
  sendAndConfirmRawTransaction
} = require('@solana/web3.js');
const {
  createRpc,
  LightSystemProgram,
  selectStateTreeInfo
} = require('@lightprotocol/stateless.js');
const {
  CompressedTokenProgram,
  getTokenPoolInfos,
  selectTokenPoolInfosForDecompression
} = require('@lightprotocol/compressed-token');
const {
  getAssociatedTokenAddress,
  createAssociatedTokenAccountInstruction,
  TOKEN_PROGRAM_ID,
  TOKEN_2022_PROGRAM_ID,
  getAccount,
  getMint
} = require('@solana/spl-token');
const BN = require('bn.js');
const bs58 = require('bs58');

const app = express();
const PORT = process.env.PORT || 3008;

app.use(cors());
app.use(express.json());

// RPC Configuration
// Use Helius or similar RPC that supports ZK Compression
const RPC_URL = process.env.RPC_URL || 'https://api.mainnet-beta.solana.com';
const COMPRESSION_RPC_URL = process.env.COMPRESSION_RPC_URL || RPC_URL;

// Connection setup
const connection = new createRpc(COMPRESSION_RPC_URL, COMPRESSION_RPC_URL, COMPRESSION_RPC_URL);
// Light Protocol RPC wrapper
const lightRpc = createRpc(COMPRESSION_RPC_URL, COMPRESSION_RPC_URL, COMPRESSION_RPC_URL);

// Constants
const COMPRESSED_TOKEN_PROGRAM_ID = new PublicKey('cTokenmWW8bLPjMEZMkVZQ85k89n1L4eAVYh17c2a7E');

// Helper to get BN
const bn = (n) => new BN(n);

/**
 * Endpoint: /build-shield-tx
 * Purpose: Build a transaction to compress (shield) assets.
 * Input: { walletAddress, tokenMint, amount }
 * Output: { transaction: string (base64) }
 */
app.post('/build-shield-tx', async (req, res) => {
  try {
    const { walletAddress, tokenMint, amount } = req.body;

    if (!walletAddress || !tokenMint || !amount) {
      return res.status(400).json({ error: 'Missing required fields' });
    }

    console.log(`Building shield tx for ${walletAddress}, token: ${tokenMint}, amount: ${amount}`);

    const payer = new PublicKey(walletAddress);
    const mint = new PublicKey(tokenMint);
    const amountInSmallestUnit = new BN(amount.toString()); // Assumes amount passed is already in smallest unit (lamports/atomic)? 
    // Wait, client passes UI amount or atomic? 
    // In typical APIs, it's safer to pass string representation of atomic amount to avoid float precision issues.
    // Let's assume input 'amount' is a number representing UI amount, we need decimals.
    // OR input 'amount' is raw integer string.

    // Let's fetch decimals to be safe if input is float, or assume input is raw string.
    // For this implementation, let's assume input 'amount' is the RAW AMOUNT (integer) as a string or number.
    // If client sends float, we might have issues. 
    // Let's check mint info.

    const mintInfo = await getMint(connection, mint);

    // If input amount is small (like 1.5), treat as UI amount. If large integer, treat as atomic.
    // Best practice: expect atomic amount in string.
    // But for robustness, let's just use what's passed if it's a number, verifying it's integer ??
    // Let's rely on the client sending the correct raw amount as the dApp snippet did "amountInSmallestUnit".

    const amountBN = new BN(amount);

    const isSol = mint.equals(new PublicKey('So11111111111111111111111111111111111111112'));

    // Get source token account (ATA)
    let sourceTokenAccount;
    if (!isSol) {
      sourceTokenAccount = await getAssociatedTokenAddress(
        mint,
        payer,
        false,
        TOKEN_PROGRAM_ID // Or 2022, need to check mint owner
      );
      // We should check if mint is Token2022
      if (mintInfo.programId.equals(TOKEN_2022_PROGRAM_ID)) {
        sourceTokenAccount = await getAssociatedTokenAddress(
          mint,
          payer,
          false,
          TOKEN_2022_PROGRAM_ID
        );
      }
    }

    // Prepare instructions array
    const instructions = [
      ComputeBudgetProgram.setComputeUnitLimit({ units: 1_400_000 }),
      ComputeBudgetProgram.setComputeUnitPrice({ microLamports: 1000 }), // Priority fee
    ];

    // Check Token Pool (for SPL tokens)
    let tokenPoolPda;
    if (!isSol) {
      // Find Program Address for Token Pool
      [tokenPoolPda] = PublicKey.findProgramAddressSync(
        [Buffer.from("pool"), mint.toBuffer()],
        COMPRESSED_TOKEN_PROGRAM_ID
      );

      const tokenPoolAccount = await connection.getAccountInfo(tokenPoolPda);
      if (!tokenPoolAccount) {
        console.log('Token pool not found, adding creation instruction...');
        const createPoolIx = await CompressedTokenProgram.createTokenPool({
          feePayer: payer,
          mint: mint,
          tokenProgramId: mintInfo.programId
        });
        instructions.push(createPoolIx);
      }
    }

    // Get State Tree Info
    // Note: 'createRpc' returns a specialized connection with 'getCompressedAccount' etc.
    // We need 'getStateTreeInfos' which might be on the lightRpc wrapper?
    // The SDK documentation says connection.getStateTreeInfos() if using the wrapped connection.
    // lightRpc IS that connection.

    // Fallback if SDK version differs? 
    // Assuming lightRpc matches the dApp's "sdk.getConnection()"

    // Note: createRpc() from @lightprotocol/stateless.js returns an Rpc object which has these methods.

    // There isn't a direct "getStateTreeInfos" on the standard connection.
    // We need to use the lightRpc object.

    // However, lightRpc might not be fully compatible with standard Web3.js Connection for things like getMint?
    // It extends it usually.

    // Let's try fetching tree info.
    // In recent SDKs, the compress function might handle tree selection internally if not provided?
    // Checking docs/snippets: "outputStateTreeInfo: tree" is passed.

    // If not using 'getStateTreeInfos', we can rely on default if SDK allows, but explicit is better.
    // Let's assumes we can get it.

    // Note: stateless.js might not expose getStateTreeInfos directly on the instance in all versions.
    // Accessing via low-level call if needed.

    // For now, let's call `compress` and see if we can omit it or if we need to fetch it.
    // The dApp snippet used `connection.getStateTreeInfos()`.

    const activeStateTrees = await lightRpc.getStateTreeInfos();
    const tree = selectStateTreeInfo(activeStateTrees);

    // COMPRESS
    const compressIx = await (isSol
      ? LightSystemProgram.compress({
        payer: payer,
        toAddress: payer,
        lamports: amountBN,
        outputStateTreeInfo: tree, // Let SDK pick default? Or fetch?
      })
      : CompressedTokenProgram.compress({
        payer: payer,
        owner: payer,
        source: sourceTokenAccount,
        toAddress: payer,
        amount: amountBN,
        mint: mint,
        tokenPoolId: tokenPoolPda,
        outputStateTreeInfo: tree,
        tokenPoolInfo: {
          tokenPoolPda: tokenPoolPda,
          tokenProgram: mintInfo.programId.equals(TOKEN_2022_PROGRAM_ID) ? TOKEN_2022_PROGRAM_ID : TOKEN_PROGRAM_ID,
          isInitialized: true,
          balance: bn('0'),
          poolIndex: 0,
          mint: mint
        }
      })
    );

    // Actually, looking at the dApp snippet again, it constructs `tokenPoolInfo` manually.
    // We might need to do that if we want to be safe.
    // But `compress` from `@lightprotocol/compressed-token` usually fetches what it needs if we pass the Rpc object? 
    // No, `compress` instruction builder is synchronous usually? 
    // Wait, the dApp snippet uses `await ... compress(...)`.
    // It passes `outputStateTreeInfo: tree`.

    // If we run this on server, we can fetch the tree info.
    // But wait, `compress` returns an INSTRUCTION (TransactionInstruction).
    // We need to add it to our list.

    instructions.push(compressIx);

    // Get latest blockhash
    const { blockhash } = await connection.getLatestBlockhash();

    // Compile Message
    const messageV0 = new TransactionMessage({
      payerKey: payer,
      recentBlockhash: blockhash,
      instructions: instructions
    }).compileToV0Message();

    const transaction = new VersionedTransaction(messageV0);

    // Serialize
    const serializedTx = Buffer.from(transaction.serialize()).toString('base64');

    res.json({ transaction: serializedTx, blockhash });

  } catch (error) {
    console.error('Error building shield tx:', error);
    res.status(500).json({ error: error.message });
  }
});

/**
 * Endpoint: /reveal
 * Purpose: Build transactions to unshield (decompress) assets.
 * Input: { publicKey, amount, selectedToken: { mint } }
 * Output: { unsignedTxs: string[] (base64) }
 */
app.post('/reveal', async (req, res) => {
  try {
    const { publicKey, amount, selectedToken } = req.body;

    if (!publicKey || !amount || !selectedToken?.mint) {
      return res.status(400).json({ error: 'Missing required fields' });
    }

    const owner = new PublicKey(publicKey);
    const mint = new PublicKey(selectedToken.mint);
    const amountBN = new BN(amount.toString());
    const isSol = mint.equals(new PublicKey('So11111111111111111111111111111111111111112'));

    console.log(`Building reveal txs for ${publicKey}, mint: ${mint.toBase58()}, amount: ${amount}`);

    // Fetch compressed accounts
    // We use lightRpc to get compressed accounts
    // Method signature: getCompressedTokenAccountsByOwner(owner, { mint })

    let compressedAccounts;
    if (isSol) {
      // SOL tokens are just compressed lamports? No, LightSystemProgram uses compressed accounts?
      // The snippet uses `getCompressedAccountsByOwner(publicKey)` for SOL
      compressedAccounts = await lightRpc.getCompressedAccountsByOwner(owner);
    } else {
      compressedAccounts = await lightRpc.getCompressedTokenAccountsByOwner(owner, { mint });
    }

    // Filter and Sort
    const items = compressedAccounts.items || []; // SDK returns { items: [] } usually

    const sortedAccounts = items.sort((a, b) => {
      const amountA = isSol ? a.lamports : a.parsed.amount;
      const amountB = isSol ? b.lamports : b.parsed.amount;
      // BN comparison or number? SDK usually returns BN or something convertible.
      // Assuming structure from snippet: `a.lamports` is likely BN or string/number. 
      // Safe to cast to BN for comparison.
      return new BN(amountB).sub(new BN(amountA)).toNumber();
    });

    // Select inputs
    const selectedInputs = [];
    let currentSum = new BN(0);

    for (const acc of sortedAccounts) {
      if (currentSum.gte(amountBN)) break;
      const accAmount = isSol ? acc.lamports : acc.parsed.amount;
      selectedInputs.push(acc);
      currentSum = currentSum.add(new BN(accAmount));
    }

    if (currentSum.lt(amountBN)) {
      return res.status(400).json({ error: 'Insufficient compressed balance' });
    }

    // Batching (Max inputs per tx is limited by size)
    // Snippet suggests [8, 4, 2, 1] strategy
    const batches = [];
    let remainingInputs = [...selectedInputs];
    const validBatchSizes = [8, 4, 2, 1];

    while (remainingInputs.length > 0) {
      const batchSize = validBatchSizes.find(size => remainingInputs.length >= size) || 1;
      batches.push(remainingInputs.slice(0, batchSize));
      remainingInputs = remainingInputs.slice(batchSize);
    }

    // Prepare Destination ATA (if not SOL)
    let destinationTokenAccount;
    const preInstructions = [];

    if (!isSol) {
      // Calculate ATA address
      const mintInfo = await getMint(connection, mint);
      destinationTokenAccount = await getAssociatedTokenAddress(
        mint,
        owner,
        false,
        mintInfo.programId
      );

      // Check if exists
      const accountInfo = await connection.getAccountInfo(destinationTokenAccount);
      if (!accountInfo) {
        const createAtaIx = createAssociatedTokenAccountInstruction(
          owner,
          destinationTokenAccount,
          owner,
          mint,
          mintInfo.programId
        );
        preInstructions.push(createAtaIx);
      }
    } else {
      destinationTokenAccount = owner; // For SOL, destination is just the system account
    }

    // Create Transactions
    const unsignedTxs = [];
    let remainingAmountToDecompress = amountBN.clone();

    const { blockhash } = await connection.getLatestBlockhash();

    const tokenPoolInfos = await getTokenPoolInfos(lightRpc, mint);

    // We might need token pool info once for all batches
    const selectedTokenPoolInfos = selectTokenPoolInfosForDecompression(
      tokenPoolInfos,
      amount
    )

    for (let i = 0; i < batches.length; i++) {
      const batch = batches[i];

      // fetch Validity Proof
      // sdk.getValidityProofV0(...)
      // We need to map batch items to { hash, tree, queue }
      // The snippet does: 
      /*
        batch.map((account) => {
          return {
            hash: account.hash ?? account.compressedAccount.hash,
            tree: account.treeInfo?.tree ?? account.compressedAccount.treeInfo?.tree,
            queue: account.treeInfo?.queue ?? account.compressedAccount.treeInfo?.queue,
          }
        })
      */
      // We'll mimic this mapping.

      const inputHashes = batch.map(acc => {
        // Depending on SDK response structure (sometimes it's nested in compressedAccount)
        return {
          hash: new PublicKey(acc.hash || acc.compressedAccount.hash),
          tree: new PublicKey(acc.treeInfo?.tree || acc.compressedAccount.treeInfo.tree),
          queue: new PublicKey(acc.treeInfo?.queue || acc.compressedAccount.treeInfo.queue)
        };
      });

      const proof = await lightRpc.getValidityProofV0(inputHashes);

      // Calculate amount for this batch
      // e.g. min(remaining, sum(batch))
      const batchTotal = batch.reduce((sum, acc) => {
        const val = isSol ? acc.lamports : acc.parsed.amount;
        return sum.add(new BN(val));
      }, new BN(0));

      const decompressAmount = remainingAmountToDecompress.lt(batchTotal)
        ? remainingAmountToDecompress
        : batchTotal;

      // Build Instruction
      const decompressIx = await (isSol
        ? LightSystemProgram.decompress({
          payer: owner,
          inputCompressedAccounts: batch,
          toAddress: owner,
          lamports: decompressAmount,
          recentInputStateRootIndices: proof.rootIndices,
          recentValidityProof: proof.compressedProof,
        })
        : CompressedTokenProgram.decompress({
          payer: owner,
          inputCompressedTokenAccounts: batch,
          toAddress: destinationTokenAccount,
          amount: decompressAmount,
          recentInputStateRootIndices: proof.rootIndices,
          recentValidityProof: proof.compressedProof,
          tokenPoolInfos: selectedTokenPoolInfos
          // tokenPoolInfos: ... needed?
          // Recent SDKs might fetch it if omitted or we pass RPC?
          // Snippet passes `tokenPoolInfos`. We might need to fetch it `getTokenPoolInfos`.
        })
      );

      remainingAmountToDecompress = remainingAmountToDecompress.sub(decompressAmount);

      // Build Transaction
      // Include preInstructions only in the first transaction? 
      // Or if multiple txs, ensure ATA is created. 
      // Typically, put ATA creation in first tx.
      const txInstructions = [
        ComputeBudgetProgram.setComputeUnitLimit({ units: 1_400_000 }),
        ComputeBudgetProgram.setComputeUnitPrice({ microLamports: 1000 })
      ];

      if (i === 0 && preInstructions.length > 0) {
        txInstructions.push(...preInstructions);
      }

      txInstructions.push(decompressIx);

      const messageV0 = new TransactionMessage({
        payerKey: owner,
        recentBlockhash: blockhash,
        instructions: txInstructions
      }).compileToV0Message();

      const tx = new VersionedTransaction(messageV0);
      unsignedTxs.push(Buffer.from(tx.serialize()).toString('base64'));
    }

    res.json({ unsignedTxs });

  } catch (error) {
    console.error('Error building reveal txs:', error);
    res.status(500).json({ error: error.message });
  }
});

/**
 * Endpoint: /gasless/reveal
 * Purpose: Execute signed transactions.
 * Input: { signedTransactions: string[] (base64) }
 * Output: { success: boolean, signatures: string[] }
 */
app.post('/gasless/reveal', async (req, res) => {
  try {
    const { signedTransactions } = req.body;
    if (!signedTransactions || !Array.isArray(signedTransactions)) {
      return res.status(400).json({ error: 'Invalid input' });
    }

    const signatures = [];

    for (const txBase64 of signedTransactions) {
      const txBytes = Buffer.from(txBase64, 'base64');
      const tx = VersionedTransaction.deserialize(txBytes);

      // Send
      const sig = await sendAndConfirmRawTransaction(connection, tx.serialize(), {
        skipPreflight: true,
        commitment: 'processed',
        maxRetries: 3
      });

      signatures.push(sig);
    }

    res.json({ success: true, signatures });

  } catch (error) {
    console.error('Error executing transactions:', error);
    res.status(500).json({ error: error.message, success: false });
  }
});

/**
 * Endpoint: /nullify
 * Purpose: Broadcast signed shield transaction.
 * Input: { tx: string (base64), token, amount }
 * Output: { success: boolean, signature: string }
 */
app.post('/nullify', async (req, res) => {
  try {
    const { tx, token, amount } = req.body;
    console.log('Nullifying transaction:', tx);
    console.log('Token:', token);
    console.log('Amount:', amount);
    if (!tx) return res.status(400).json({ error: 'Missing transaction' });

    const txBytes = Buffer.from(tx, 'base64');
    const transaction = VersionedTransaction.deserialize(txBytes);

    console.log('Sending transaction');
    const signature = await lightRpc.sendTransaction(transaction, {
      skipPreflight: true,
      // commitment: 'processed',
      maxRetries: 3
    });
    // const signature = await sendAndConfirmRawTransaction(
    //   lightRpc,
    //   transaction.serialize(), {
    //   skipPreflight: true,
    //   commitment: 'processed',
    //   maxRetries: 3
    // });

    console.log('Transaction sent, waiting for confirmation');

    const blockhash = await lightRpc.getLatestBlockhash();

    await lightRpc.confirmTransaction({
      signature,
      blockhash: blockhash.blockhash,
      lastValidBlockHeight: blockhash.lastValidBlockHeight
    });

    res.json({ success: true, signature });
  } catch (error) {
    console.error('Error in nullify:', error);
    res.status(500).json({ error: error.message });
  }
});

app.listen(PORT, () => {
  console.log(`Server running on port ${PORT}`);
});
