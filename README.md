# **Blockchain Lottery — Solidity Smart Contract + React Frontend**

**Technologies Used:** Solidity ^0.8.20, Foundry (Forge, Anvil), forge-std, React 18, ethers.js v6, MetaMask

**Project Description:**

A complete blockchain-based lottery dApp. Players buy tickets with ETH through a dark black-and-gold web frontend connected to MetaMask. Every ticket is recorded on-chain in the `Lottery` smart contract and its price goes into the prize pool. When the owner draws, one ticket is chosen at random and its holder receives the entire pool, after which a fresh round begins automatically. Buying more tickets gives a player more entries and therefore better odds. The project is built with Foundry for the contract, tests and deployment, and a no-build-step React + ethers.js frontend, so it runs anywhere with a simple static server.

**Key Features:**

- Ticket purchase with exact-price enforcement (0.01 ETH per ticket by default) — wrong amounts revert with a custom error
- Multiple tickets per player allowed; each ticket is a separate entry in the draw
- Live prize pool, tickets sold, your tickets, round number and recent winner shown in the frontend
- Owner-only draw (`pickWinner`) that pays the whole pool to one random ticket holder
- Round tracking with `lotteryId`, `recentWinner`, and automatic reset after every draw
- Events `TicketPurchased` and `WinnerPicked` for frontend/history tracking
- Reentrancy-safe payout using checks-effects-interactions (state reset before the ETH transfer)
- Plain ETH transfers revert, so the prize pool always matches tickets sold
- MetaMask connect, account/network detection, owner-only "Pick Winner" button in the UI
- Custom errors and full NatSpec comments for clean, gas-friendly code

**How It Works:**

1. The owner deploys `Lottery` with a ticket price (the deploy script uses 0.01 ether).
2. A player connects MetaMask in the frontend and clicks **Buy Ticket**, which calls `enter()` with exactly the ticket price.
3. Each purchase adds one entry to the `players` array and grows the prize pool.
4. The owner clicks **Pick Winner**, which calls `pickWinner()`. The contract picks a pseudo-random index, records the winner, resets the round, and sends the entire balance to the winner.
5. A new round starts immediately and players can buy tickets again.

**Testing:**

17 tests passed, 0 failed. Tests cover entering with the exact price, reverts on too little / too much ETH, multiple tickets, prize pool growth, non-owner draw rejection, draw with no players, winner receiving the full pool, player reset and round increment after a draw, event emission, plain-transfer rejection, a full second round, and a fuzz test proving the winner is always an entered player.

**Run Locally:**

```bash
# 1. Install dependencies (forge-std is not committed)
forge install foundry-rs/forge-std

# 2. Run the tests
forge test -vv

# 3. Start a local chain in one terminal
anvil

# 4. Deploy to Anvil in another terminal
#    (use one of the private keys Anvil prints — local test keys only)
forge script script/Deploy.s.sol \
  --rpc-url http://127.0.0.1:8545 \
  --private-key <anvil-private-key> \
  --broadcast
```

Then copy the deployed contract address from the script output, paste it into `CONTRACT_ADDRESS` at the top of `frontend/app.js`, import the same Anvil account into MetaMask (network: `http://127.0.0.1:8545`, chain ID 31337), and serve the frontend:

```bash
npx serve frontend
```

Open the printed URL, connect MetaMask, and buy a ticket.

**Deploy to Sepolia:**

```bash
# Put these in a .env file (already gitignored) — never commit real keys
# SEPOLIA_RPC_URL=https://...
# PRIVATE_KEY=0x...

forge script script/Deploy.s.sol \
  --rpc-url $SEPOLIA_RPC_URL \
  --private-key $PRIVATE_KEY \
  --broadcast
```

After deployment, paste the Sepolia contract address into `CONTRACT_ADDRESS` in `frontend/app.js`, switch MetaMask to Sepolia, get free test ETH from a Sepolia faucet, and play. The frontend can be hosted on any static host (Netlify, Vercel, GitHub Pages) since there is no build step.

**Project Structure:**

```
blockchain-lottery/
├── src/Lottery.sol          # The lottery smart contract
├── test/Lottery.t.sol       # Foundry tests (17 passing)
├── script/Deploy.s.sol      # Deployment script (0.01 ether ticket)
├── frontend/
│   ├── index.html           # Page shell (React + ethers via CDN)
│   ├── styles.css           # Dark black & gold theme
│   └── app.js               # Wallet + contract logic (set CONTRACT_ADDRESS here)
├── foundry.toml
└── README.md
```

**Security Notes:**

- **Randomness:** the winner index uses `keccak256(block.prevrandao, block.timestamp, players.length)`. This is pseudo-random and can be influenced by block validators, so it is fine for learning and testnets but **not** for a real-money lottery. Production lotteries should use **Chainlink VRF** for verifiable randomness.
- **Payout safety:** the contract resets the round state before sending the prize (checks-effects-interactions) and checks the transfer result, which prevents reentrancy from draining the pool.
- **Owner trust:** only the owner can trigger a draw. Players must trust the owner to draw fairly and on time; a production version would add a draw deadline and refund path.
- **Keys:** never commit a real private key. `.env` is gitignored; use testnet keys for demos.
