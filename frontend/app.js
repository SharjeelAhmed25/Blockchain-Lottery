/* ============================================================
   Blockchain Lottery — frontend logic
   React 18 + ethers.js v6, no build step.
   ============================================================ */

// ------------------------------------------------------------
// CONFIG: after deploying the contract, paste its address here.
// Example: "0x5FbDB2315678afecb367f032d93F642f64180aa3"
// ------------------------------------------------------------
const CONTRACT_ADDRESS = "PASTE_DEPLOYED_CONTRACT_ADDRESS_HERE";

// Only the functions/events the frontend needs (human-readable ABI).
const LOTTERY_ABI = [
  "function owner() view returns (address)",
  "function ticketPrice() view returns (uint256)",
  "function lotteryId() view returns (uint256)",
  "function recentWinner() view returns (address)",
  "function getPrizePool() view returns (uint256)",
  "function playerCount() view returns (uint256)",
  "function ticketsOf(address player) view returns (uint256)",
  "function enter() payable",
  "function pickWinner()",
  "event TicketPurchased(address indexed player, uint256 indexed round)",
  "event WinnerPicked(address indexed winner, uint256 prize, uint256 indexed round)",
];

const { useState, useEffect, useCallback } = React;

const isConfigured = CONTRACT_ADDRESS.startsWith("0x") && CONTRACT_ADDRESS.length === 42;

// "0x1234...abcd" style short address for display.
function shortAddress(address) {
  if (!address) return "";
  return address.slice(0, 6) + "..." + address.slice(-4);
}

// Friendly names for common networks.
function networkName(chainId) {
  const names = {
    1n: "Ethereum Mainnet",
    11155111n: "Sepolia Testnet",
    31337n: "Anvil (Local)",
    137n: "Polygon",
    56n: "BNB Chain",
  };
  return names[chainId] || "Chain " + chainId.toString();
}

// Turn ethers errors into a short, readable message.
function friendlyError(err) {
  if (err && err.code === "ACTION_REJECTED") return "Transaction rejected in MetaMask.";
  if (err && err.reason) return err.reason;
  if (err && err.shortMessage) return err.shortMessage;
  return (err && err.message) || "Something went wrong.";
}

function App() {
  const [account, setAccount] = useState(null);
  const [chainId, setChainId] = useState(null);
  const [owner, setOwner] = useState(null);
  const [ticketPrice, setTicketPrice] = useState(null); // wei (BigInt)
  const [prizePool, setPrizePool] = useState(null); // wei (BigInt)
  const [playerCount, setPlayerCount] = useState(null);
  const [myTickets, setMyTickets] = useState(null);
  const [recentWinner, setRecentWinner] = useState(null);
  const [round, setRound] = useState(null);
  const [status, setStatus] = useState(null); // { type: "info"|"success"|"error", text }
  const [busy, setBusy] = useState(false);

  const hasMetaMask = typeof window.ethereum !== "undefined";
  const isOwner =
    account && owner && account.toLowerCase() === owner.toLowerCase();

  // Read all public data from the contract.
  const refresh = useCallback(async (currentAccount) => {
    if (!hasMetaMask || !isConfigured) return;
    try {
      const provider = new ethers.BrowserProvider(window.ethereum);
      const contract = new ethers.Contract(CONTRACT_ADDRESS, LOTTERY_ABI, provider);

      const [ownerAddr, price, pool, count, winner, roundId] = await Promise.all([
        contract.owner(),
        contract.ticketPrice(),
        contract.getPrizePool(),
        contract.playerCount(),
        contract.recentWinner(),
        contract.lotteryId(),
      ]);

      setOwner(ownerAddr);
      setTicketPrice(price);
      setPrizePool(pool);
      setPlayerCount(count);
      setRecentWinner(winner);
      setRound(roundId);

      const who = currentAccount || account;
      if (who) {
        setMyTickets(await contract.ticketsOf(who));
      } else {
        setMyTickets(null);
      }
    } catch (err) {
      setStatus({
        type: "error",
        text: "Could not read the contract. Check the contract address and that MetaMask is on the right network. (" + friendlyError(err) + ")",
      });
    }
  }, [account, hasMetaMask]);

  // Connect MetaMask.
  async function connectWallet() {
    if (!hasMetaMask) {
      setStatus({ type: "error", text: "MetaMask is not installed. Install it from metamask.io, then refresh this page." });
      return;
    }
    try {
      setBusy(true);
      const provider = new ethers.BrowserProvider(window.ethereum);
      const accounts = await provider.send("eth_requestAccounts", []);
      const network = await provider.getNetwork();
      setAccount(accounts[0]);
      setChainId(network.chainId);
      setStatus({ type: "success", text: "Wallet connected: " + shortAddress(accounts[0]) });
      await refresh(accounts[0]);
    } catch (err) {
      setStatus({ type: "error", text: friendlyError(err) });
    } finally {
      setBusy(false);
    }
  }

  // Get a signer-connected contract for sending transactions.
  async function getSignerContract() {
    const provider = new ethers.BrowserProvider(window.ethereum);
    const signer = await provider.getSigner();
    return new ethers.Contract(CONTRACT_ADDRESS, LOTTERY_ABI, signer);
  }

  // Buy one ticket (sends exactly ticketPrice).
  async function buyTicket() {
    try {
      setBusy(true);
      setStatus({ type: "info", text: "Confirm the ticket purchase in MetaMask..." });
      const contract = await getSignerContract();
      const price = ticketPrice !== null ? ticketPrice : await contract.ticketPrice();
      const tx = await contract.enter({ value: price });
      setStatus({ type: "info", text: "Ticket transaction sent, waiting for confirmation..." });
      await tx.wait();
      setStatus({ type: "success", text: "Ticket purchased. Good luck!" });
      await refresh();
    } catch (err) {
      setStatus({ type: "error", text: friendlyError(err) });
    } finally {
      setBusy(false);
    }
  }

  // Owner only: draw the winner.
  async function pickWinner() {
    try {
      setBusy(true);
      setStatus({ type: "info", text: "Confirm the draw in MetaMask..." });
      const contract = await getSignerContract();
      const tx = await contract.pickWinner();
      setStatus({ type: "info", text: "Draw transaction sent, waiting for confirmation..." });
      await tx.wait();
      setStatus({ type: "success", text: "Winner picked and prize sent. A new round has started!" });
      await refresh();
    } catch (err) {
      setStatus({ type: "error", text: friendlyError(err) });
    } finally {
      setBusy(false);
    }
  }

  // On load: if MetaMask already connected this site, pick the account up.
  // Also react to account / network changes in MetaMask.
  useEffect(() => {
    if (!hasMetaMask) return;

    (async () => {
      try {
        const provider = new ethers.BrowserProvider(window.ethereum);
        const accounts = await provider.send("eth_accounts", []);
        const network = await provider.getNetwork();
        setChainId(network.chainId);
        if (accounts.length > 0) {
          setAccount(accounts[0]);
          await refresh(accounts[0]);
        } else {
          await refresh(null);
        }
      } catch (err) {
        // Silent on load; the user can still press Connect.
      }
    })();

    const onAccountsChanged = (accounts) => {
      const next = accounts.length > 0 ? accounts[0] : null;
      setAccount(next);
      refresh(next);
    };
    const onChainChanged = () => window.location.reload();

    window.ethereum.on("accountsChanged", onAccountsChanged);
    window.ethereum.on("chainChanged", onChainChanged);
    return () => {
      window.ethereum.removeListener("accountsChanged", onAccountsChanged);
      window.ethereum.removeListener("chainChanged", onChainChanged);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const fmtEth = (wei) => (wei === null ? "—" : ethers.formatEther(wei) + " ETH");
  const zeroAddress = "0x0000000000000000000000000000000000000000";

  return (
    <div className="app">
      <header className="header">
        <div className="logo">🎰 Blockchain Lottery</div>
        <div className="wallet-box">
          {chainId !== null && <span className="network-chip">{networkName(chainId)}</span>}
          {account ? (
            <span className="account-chip">{shortAddress(account)}</span>
          ) : (
            <button className="btn btn-gold" onClick={connectWallet} disabled={busy}>
              Connect MetaMask
            </button>
          )}
        </div>
      </header>

      <section className="hero">
        <h1>One ticket. One winner. Whole pool.</h1>
        <p>
          Buy a ticket with ETH, every ticket goes into the prize pool, and one
          lucky player takes it all. More tickets = better chances.
        </p>

        <div className="prize-pool">
          <div className="prize-label">Prize Pool — Round {round === null ? "—" : round.toString()}</div>
          <div className="prize-amount">{fmtEth(prizePool)}</div>
          <div className="prize-sub">Winner takes the entire pool</div>
        </div>
      </section>

      {!hasMetaMask && (
        <div className="notice">
          <strong>MetaMask not found.</strong> Install the MetaMask browser
          extension from <code>metamask.io</code>, create a wallet, then refresh
          this page to play.
        </div>
      )}

      {hasMetaMask && !isConfigured && (
        <div className="notice">
          <strong>Almost ready — contract address not set yet.</strong> Deploy
          the contract first (see the README), then paste the deployed address
          into <code>CONTRACT_ADDRESS</code> at the top of{" "}
          <code>frontend/app.js</code> and refresh. The interface below is a
          preview until then.
        </div>
      )}

      <section className="cards">
        <div className="card">
          <div className="label">Ticket Price</div>
          <div className="value">{fmtEth(ticketPrice)}</div>
        </div>
        <div className="card">
          <div className="label">Tickets Sold</div>
          <div className="value">{playerCount === null ? "—" : playerCount.toString()}</div>
        </div>
        <div className="card">
          <div className="label">Your Tickets</div>
          <div className="value">
            {!account ? "Connect wallet" : myTickets === null ? "—" : myTickets.toString()}
          </div>
        </div>
        <div className="card">
          <div className="label">Recent Winner</div>
          <div className="value small">
            {!recentWinner || recentWinner === zeroAddress
              ? "No draw yet"
              : shortAddress(recentWinner)}
          </div>
        </div>
      </section>

      <section className="actions">
        {account ? (
          <button
            className="btn btn-gold btn-big"
            onClick={buyTicket}
            disabled={busy || !isConfigured}
          >
            🎟️ Buy Ticket{ ticketPrice !== null ? " — " + fmtEth(ticketPrice) : "" }
          </button>
        ) : (
          <button className="btn btn-gold btn-big" onClick={connectWallet} disabled={busy}>
            Connect MetaMask to Play
          </button>
        )}

        {isOwner && (
          <React.Fragment>
            <button
              className="btn btn-outline btn-big"
              onClick={pickWinner}
              disabled={busy || !isConfigured || playerCount === 0n}
            >
              🏆 Pick Winner (Owner)
            </button>
            <div className="owner-note">
              You are the contract owner. Drawing sends the whole pool to a
              random ticket holder and starts the next round.
            </div>
          </React.Fragment>
        )}
      </section>

      {status && <div className={"status status-" + status.type}>{status.text}</div>}

      <footer className="footer">
        Built with Solidity, Foundry, React and ethers.js.
        <br />
        Demo project — randomness is pseudo-random; production lotteries should
        use Chainlink VRF.
      </footer>
    </div>
  );
}

ReactDOM.createRoot(document.getElementById("root")).render(<App />);
