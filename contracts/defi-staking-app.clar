(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_NO_STAKE_FOUND (err u103))
(define-constant ERR_POOL_NOT_FOUND (err u104))
(define-constant ERR_POOL_EXISTS (err u105))
(define-constant ERR_INSUFFICIENT_LIQUIDITY (err u106))
(define-constant ERR_SLIPPAGE_TOO_HIGH (err u107))
(define-constant ERR_NO_FARM_FOUND (err u108))
(define-constant ERR_FLASH_LOAN_NOT_REPAID (err u109))
(define-constant ERR_INSUFFICIENT_POOL_BALANCE (err u110))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u111))
(define-constant ERR_ALREADY_VOTED (err u112))
(define-constant ERR_VOTING_ENDED (err u113))
(define-constant ERR_PROPOSAL_NOT_PASSED (err u114))
(define-constant ERR_PROPOSAL_ALREADY_EXECUTED (err u115))
(define-constant ERR_INVALID_REFERRER (err u116))
(define-constant ERR_ALREADY_REFERRED (err u117))

(define-data-var total-staked uint u0)
(define-data-var referral-reward-rate uint u50)
(define-data-var proposal-counter uint u0)
(define-data-var voting-period uint u1008)
(define-data-var flash-loan-fee uint u9)
(define-data-var farm-counter uint u0)
(define-data-var reward-rate uint u10)
(define-data-var pool-counter uint u0)
(define-data-var protocol-fee uint u30)

(define-map stakes
  { staker: principal }
  {
    amount: uint,
    reward-debt: uint,
    stake-block: uint,
    last-claim-block: uint
  }
)

(define-map liquidity-pools
  { pool-id: uint }
  {
    token-a-reserve: uint,
    token-b-reserve: uint,
    total-liquidity: uint,
    creator: principal,
    fee-rate: uint
  }
)

(define-map user-liquidity
  { user: principal, pool-id: uint }
  { liquidity-tokens: uint }
)

(define-map token-balances
  { user: principal, token: (string-ascii 10) }
  { balance: uint }
)

(define-map pool-fees
  { pool-id: uint }
  { accumulated-fees-a: uint, accumulated-fees-b: uint }
)

(define-map yield-farms
  { farm-id: uint }
  {
    pool-id: uint,
    reward-per-block: uint,
    total-staked-lp: uint,
    last-reward-block: uint,
    accumulated-reward-per-share: uint
  }
)

(define-map farm-stakes
  { user: principal, farm-id: uint }
  {
    lp-amount: uint,
    reward-debt: uint,
    entry-block: uint
  }
)

(define-map flash-loan-balances
  { user: principal, pool-id: uint, token: (string-ascii 10) }
  { borrowed-amount: uint, fee-amount: uint }
)

(define-map governance-proposals
  { proposal-id: uint }
  {
    title: (string-ascii 50),
    description: (string-ascii 200),
    proposer: principal,
    parameter: (string-ascii 20),
    new-value: uint,
    votes-for: uint,
    votes-against: uint,
    start-block: uint,
    end-block: uint,
    executed: bool
  }
)

(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  { vote: bool, voting-power: uint }
)

(define-map referrals
  { referee: principal }
  { referrer: principal, joined-block: uint }
)

(define-map referral-earnings
  { referrer: principal }
  { total-earned: uint, total-referrals: uint }
)

(define-private (calculate-rewards (staker principal))
  (let (
    (stake-info (unwrap! (map-get? stakes { staker: staker }) u0))
    (blocks-staked (- stacks-block-height (get last-claim-block stake-info)))
    (base-reward (* (get amount stake-info) (var-get reward-rate)))
    (time-multiplier (/ blocks-staked u144))
    (bonus-multiplier (if (> blocks-staked u1008) u120 u100))
  )
    (/ (* (* base-reward time-multiplier) bonus-multiplier) u1000000)
  )
)

(define-private (update-total-staked (amount uint) (is-add bool))
  (if is-add
    (var-set total-staked (+ (var-get total-staked) amount))
    (var-set total-staked (- (var-get total-staked) amount))
  )
)

(define-private (mint-tokens (user principal) (token (string-ascii 10)) (amount uint))
  (let (
    (current-balance (default-to u0 (get balance (map-get? token-balances { user: user, token: token }))))
  )
    (map-set token-balances
      { user: user, token: token }
      { balance: (+ current-balance amount) }
    )
  )
)

(define-private (burn-tokens (user principal) (token (string-ascii 10)) (amount uint))
  (let (
    (current-balance (default-to u0 (get balance (map-get? token-balances { user: user, token: token }))))
  )
    (asserts! (>= current-balance amount) ERR_INSUFFICIENT_BALANCE)
    (map-set token-balances
      { user: user, token: token }
      { balance: (- current-balance amount) }
    )
    (ok true)
  )
)

(define-private (calculate-swap-output (input-amount uint) (input-reserve uint) (output-reserve uint) (fee-rate uint))
  (let (
    (input-with-fee (* input-amount (- u1000 fee-rate)))
    (numerator (* input-with-fee output-reserve))
    (denominator (+ (* input-reserve u1000) input-with-fee))
  )
    (/ numerator denominator)
  )
)

(define-private (update-farm-rewards (farm-id uint))
  (let (
    (farm-info (unwrap! (map-get? yield-farms { farm-id: farm-id }) (err u0)))
    (current-block stacks-block-height)
    (last-reward-block (get last-reward-block farm-info))
    (blocks-elapsed (- current-block last-reward-block))
    (reward-per-block (get reward-per-block farm-info))
    (total-staked-lp (get total-staked-lp farm-info))
    (total-rewards (* blocks-elapsed reward-per-block))
    (reward-per-share-increase (if (> total-staked-lp u0) (/ (* total-rewards u1000000) total-staked-lp) u0))
  )
    (map-set yield-farms
      { farm-id: farm-id }
      {
        pool-id: (get pool-id farm-info),
        reward-per-block: reward-per-block,
        total-staked-lp: total-staked-lp,
        last-reward-block: current-block,
        accumulated-reward-per-share: (+ (get accumulated-reward-per-share farm-info) reward-per-share-increase)
      }
    )
    (ok true)
  )
)

(define-private (calculate-farm-rewards (user principal) (farm-id uint))
  (let (
    (farm-info (unwrap! (map-get? yield-farms { farm-id: farm-id }) u0))
    (stake-info (unwrap! (map-get? farm-stakes { user: user, farm-id: farm-id }) u0))
    (lp-amount (get lp-amount stake-info))
    (reward-debt (get reward-debt stake-info))
    (accumulated-reward-per-share (get accumulated-reward-per-share farm-info))
    (pending-rewards (/ (* lp-amount accumulated-reward-per-share) u1000000))
  )
    (if (> pending-rewards reward-debt)
      (- pending-rewards reward-debt)
      u0
    )
  )
)

(define-private (get-voting-power (voter principal))
  (let (
    (stake-info (map-get? stakes { staker: voter }))
  )
    (match stake-info
      stake-data (get amount stake-data)
      u0
    )
  )
)

(define-private (execute-parameter-change (parameter (string-ascii 20)) (new-value uint))
  (if (is-eq parameter "reward-rate")
    (begin (var-set reward-rate new-value) (ok true))
    (if (is-eq parameter "flash-loan-fee")
      (begin (var-set flash-loan-fee new-value) (ok true))
      (if (is-eq parameter "voting-period")
        (begin (var-set voting-period new-value) (ok true))
        (if (is-eq parameter "referral-reward-rate")
          (begin (var-set referral-reward-rate new-value) (ok true))
          (err u0)
        )
      )
    )
  )
)

(define-private (distribute-referral-reward (referee principal) (reward-amount uint))
  (let (
    (referral-info (map-get? referrals { referee: referee }))
  )
    (match referral-info
      ref-data
      (begin
        (let (
          (referrer (get referrer ref-data))
          (referral-bonus (/ (* reward-amount (var-get referral-reward-rate)) u1000))
          (current-earnings (default-to { total-earned: u0, total-referrals: u0 } 
                            (map-get? referral-earnings { referrer: referrer })))
        )
          (map-set referral-earnings
            { referrer: referrer }
            {
              total-earned: (+ (get total-earned current-earnings) referral-bonus),
              total-referrals: (get total-referrals current-earnings)
            }
          )
          (mint-tokens referrer "REFERRAL" referral-bonus)
        )
        true
      )
      true
    )
  )
)

(define-private (get-pool-balance (pool-id uint) (token (string-ascii 10)))
  (let (
    (pool-info (unwrap! (map-get? liquidity-pools { pool-id: pool-id }) u0))
  )
    (if (is-eq token "TOKEN-A")
      (get token-a-reserve pool-info)
      (get token-b-reserve pool-info)
    )
  )
)

(define-private (update-pool-balance (pool-id uint) (token (string-ascii 10)) (new-balance uint))
  (let (
    (pool-info (unwrap! (map-get? liquidity-pools { pool-id: pool-id }) (err u0)))
  )
    (if (is-eq token "TOKEN-A")
      (map-set liquidity-pools
        { pool-id: pool-id }
        {
          token-a-reserve: new-balance,
          token-b-reserve: (get token-b-reserve pool-info),
          total-liquidity: (get total-liquidity pool-info),
          creator: (get creator pool-info),
          fee-rate: (get fee-rate pool-info)
        }
      )
      (map-set liquidity-pools
        { pool-id: pool-id }
        {
          token-a-reserve: (get token-a-reserve pool-info),
          token-b-reserve: new-balance,
          total-liquidity: (get total-liquidity pool-info),
          creator: (get creator pool-info),
          fee-rate: (get fee-rate pool-info)
        }
      )
    )
    (ok true)
  )
)

(define-public (stake (amount uint))
  (let (
    (existing-stake (map-get? stakes { staker: tx-sender }))
  )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (match existing-stake
      stake-data
      (let (
        (pending-rewards (calculate-rewards tx-sender))
        (new-amount (+ (get amount stake-data) amount))
      )
        (map-set stakes
          { staker: tx-sender }
          {
            amount: new-amount,
            reward-debt: (+ (get reward-debt stake-data) pending-rewards),
            stake-block: (get stake-block stake-data),
            last-claim-block: stacks-block-height
          }
        )
        (update-total-staked amount true)
        (ok new-amount)
      )
      (begin
        (map-set stakes
          { staker: tx-sender }
          {
            amount: amount,
            reward-debt: u0,
            stake-block: stacks-block-height,
            last-claim-block: stacks-block-height
          }
        )
        (update-total-staked amount true)
        (ok amount)
      )
    )
  )
)

(define-public (unstake (amount uint))
  (let (
    (stake-info (unwrap! (map-get? stakes { staker: tx-sender }) ERR_NO_STAKE_FOUND))
    (staked-amount (get amount stake-info))
    (pending-rewards (calculate-rewards tx-sender))
  )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= staked-amount amount) ERR_INSUFFICIENT_BALANCE)
    (if (is-eq staked-amount amount)
      (begin
        (map-delete stakes { staker: tx-sender })
        (update-total-staked amount false)
        (mint-tokens tx-sender "REWARD" pending-rewards)
        (ok amount)
      )
      (begin
        (map-set stakes
          { staker: tx-sender }
          {
            amount: (- staked-amount amount),
            reward-debt: (get reward-debt stake-info),
            stake-block: (get stake-block stake-info),
            last-claim-block: stacks-block-height
          }
        )
        (update-total-staked amount false)
        (mint-tokens tx-sender "REWARD" pending-rewards)
        (ok amount)
      )
    )
  )
)

(define-public (claim-rewards)
  (let (
    (stake-info (unwrap! (map-get? stakes { staker: tx-sender }) ERR_NO_STAKE_FOUND))
    (pending-rewards (calculate-rewards tx-sender))
    (total-rewards (+ pending-rewards (get reward-debt stake-info)))
  )
    (asserts! (> total-rewards u0) ERR_INVALID_AMOUNT)
    (map-set stakes
      { staker: tx-sender }
      {
        amount: (get amount stake-info),
        reward-debt: u0,
        stake-block: (get stake-block stake-info),
        last-claim-block: stacks-block-height
      }
    )
    (distribute-referral-reward tx-sender total-rewards)
    (mint-tokens tx-sender "REWARD" total-rewards)
    (ok total-rewards)
  )
)

(define-public (create-liquidity-pool (token-a-amount uint) (token-b-amount uint) (fee-rate uint))
  (let (
    (pool-id (+ (var-get pool-counter) u1))
    (initial-liquidity (pow (* token-a-amount token-b-amount) u1))
  )
    (asserts! (> token-a-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> token-b-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (<= fee-rate u100) ERR_INVALID_AMOUNT)
    (try! (burn-tokens tx-sender "TOKEN-A" token-a-amount))
    (try! (burn-tokens tx-sender "TOKEN-B" token-b-amount))
    (map-set liquidity-pools
      { pool-id: pool-id }
      {
        token-a-reserve: token-a-amount,
        token-b-reserve: token-b-amount,
        total-liquidity: initial-liquidity,
        creator: tx-sender,
        fee-rate: fee-rate
      }
    )
    (map-set user-liquidity
      { user: tx-sender, pool-id: pool-id }
      { liquidity-tokens: initial-liquidity }
    )
    (map-set pool-fees
      { pool-id: pool-id }
      { accumulated-fees-a: u0, accumulated-fees-b: u0 }
    )
    (var-set pool-counter pool-id)
    (ok pool-id)
  )
)

(define-public (add-liquidity (pool-id uint) (token-a-amount uint) (token-b-amount uint))
  (let (
    (pool-info (unwrap! (map-get? liquidity-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
    (reserve-a (get token-a-reserve pool-info))
    (reserve-b (get token-b-reserve pool-info))
    (total-liquidity (get total-liquidity pool-info))
    (liquidity-minted (/ (* token-a-amount total-liquidity) reserve-a))
    (current-user-liquidity (default-to u0 (get liquidity-tokens (map-get? user-liquidity { user: tx-sender, pool-id: pool-id }))))
  )
    (asserts! (> token-a-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> token-b-amount u0) ERR_INVALID_AMOUNT)
    (try! (burn-tokens tx-sender "TOKEN-A" token-a-amount))
    (try! (burn-tokens tx-sender "TOKEN-B" token-b-amount))
    (map-set liquidity-pools
      { pool-id: pool-id }
      {
        token-a-reserve: (+ reserve-a token-a-amount),
        token-b-reserve: (+ reserve-b token-b-amount),
        total-liquidity: (+ total-liquidity liquidity-minted),
        creator: (get creator pool-info),
        fee-rate: (get fee-rate pool-info)
      }
    )
    (map-set user-liquidity
      { user: tx-sender, pool-id: pool-id }
      { liquidity-tokens: (+ current-user-liquidity liquidity-minted) }
    )
    (ok liquidity-minted)
  )
)

(define-public (remove-liquidity (pool-id uint) (liquidity-amount uint))
  (let (
    (pool-info (unwrap! (map-get? liquidity-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
    (user-liquidity-info (unwrap! (map-get? user-liquidity { user: tx-sender, pool-id: pool-id }) ERR_INSUFFICIENT_LIQUIDITY))
    (user-liquidity-tokens (get liquidity-tokens user-liquidity-info))
    (total-liquidity (get total-liquidity pool-info))
    (token-a-amount (/ (* liquidity-amount (get token-a-reserve pool-info)) total-liquidity))
    (token-b-amount (/ (* liquidity-amount (get token-b-reserve pool-info)) total-liquidity))
  )
    (asserts! (> liquidity-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= user-liquidity-tokens liquidity-amount) ERR_INSUFFICIENT_LIQUIDITY)
    (map-set liquidity-pools
      { pool-id: pool-id }
      {
        token-a-reserve: (- (get token-a-reserve pool-info) token-a-amount),
        token-b-reserve: (- (get token-b-reserve pool-info) token-b-amount),
        total-liquidity: (- total-liquidity liquidity-amount),
        creator: (get creator pool-info),
        fee-rate: (get fee-rate pool-info)
      }
    )
    (map-set user-liquidity
      { user: tx-sender, pool-id: pool-id }
      { liquidity-tokens: (- user-liquidity-tokens liquidity-amount) }
    )
    (mint-tokens tx-sender "TOKEN-A" token-a-amount)
    (mint-tokens tx-sender "TOKEN-B" token-b-amount)
    (ok { token-a: token-a-amount, token-b: token-b-amount })
  )
)

(define-public (swap-a-for-b (pool-id uint) (amount-in uint) (min-amount-out uint))
  (let (
    (pool-info (unwrap! (map-get? liquidity-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
    (reserve-a (get token-a-reserve pool-info))
    (reserve-b (get token-b-reserve pool-info))
    (fee-rate (get fee-rate pool-info))
    (amount-out (calculate-swap-output amount-in reserve-a reserve-b fee-rate))
    (fee-amount (/ (* amount-in fee-rate) u1000))
    (current-fees (unwrap! (map-get? pool-fees { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
  )
    (asserts! (> amount-in u0) ERR_INVALID_AMOUNT)
    (asserts! (>= amount-out min-amount-out) ERR_SLIPPAGE_TOO_HIGH)
    (try! (burn-tokens tx-sender "TOKEN-A" amount-in))
    (mint-tokens tx-sender "TOKEN-B" amount-out)
    (map-set liquidity-pools
      { pool-id: pool-id }
      {
        token-a-reserve: (+ reserve-a amount-in),
        token-b-reserve: (- reserve-b amount-out),
        total-liquidity: (get total-liquidity pool-info),
        creator: (get creator pool-info),
        fee-rate: fee-rate
      }
    )
    (map-set pool-fees
      { pool-id: pool-id }
      {
        accumulated-fees-a: (+ (get accumulated-fees-a current-fees) fee-amount),
        accumulated-fees-b: (get accumulated-fees-b current-fees)
      }
    )
    (ok amount-out)
  )
)

(define-public (create-yield-farm (pool-id uint) (reward-per-block uint))
  (let (
    (farm-id (+ (var-get farm-counter) u1))
    (pool-info (unwrap! (map-get? liquidity-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (> reward-per-block u0) ERR_INVALID_AMOUNT)
    (map-set yield-farms
      { farm-id: farm-id }
      {
        pool-id: pool-id,
        reward-per-block: reward-per-block,
        total-staked-lp: u0,
        last-reward-block: stacks-block-height,
        accumulated-reward-per-share: u0
      }
    )
    (var-set farm-counter farm-id)
    (ok farm-id)
  )
)

(define-public (stake-lp (farm-id uint) (lp-amount uint))
  (let (
    (farm-info (unwrap! (map-get? yield-farms { farm-id: farm-id }) ERR_NO_FARM_FOUND))
    (pool-id (get pool-id farm-info))
    (user-liquidity-info (unwrap! (map-get? user-liquidity { user: tx-sender, pool-id: pool-id }) ERR_INSUFFICIENT_LIQUIDITY))
    (available-lp (get liquidity-tokens user-liquidity-info))
    (existing-stake (map-get? farm-stakes { user: tx-sender, farm-id: farm-id }))
  )
    (asserts! (> lp-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= available-lp lp-amount) ERR_INSUFFICIENT_LIQUIDITY)
    (try! (update-farm-rewards farm-id))
    (let (
      (updated-farm-info (unwrap! (map-get? yield-farms { farm-id: farm-id }) ERR_NO_FARM_FOUND))
      (accumulated-reward-per-share (get accumulated-reward-per-share updated-farm-info))
      (new-reward-debt (/ (* lp-amount accumulated-reward-per-share) u1000000))
    )
      (match existing-stake
        stake-data
        (let (
          (current-lp (get lp-amount stake-data))
          (pending-rewards (calculate-farm-rewards tx-sender farm-id))
        )
          (map-set farm-stakes
            { user: tx-sender, farm-id: farm-id }
            {
              lp-amount: (+ current-lp lp-amount),
              reward-debt: (+ (get reward-debt stake-data) new-reward-debt pending-rewards),
              entry-block: (get entry-block stake-data)
            }
          )
          (mint-tokens tx-sender "FARM-RWD" pending-rewards)
        )
        (map-set farm-stakes
          { user: tx-sender, farm-id: farm-id }
          {
            lp-amount: lp-amount,
            reward-debt: new-reward-debt,
            entry-block: stacks-block-height
          }
        )
      )
      (map-set user-liquidity
        { user: tx-sender, pool-id: pool-id }
        { liquidity-tokens: (- available-lp lp-amount) }
      )
      (map-set yield-farms
        { farm-id: farm-id }
        {
          pool-id: pool-id,
          reward-per-block: (get reward-per-block updated-farm-info),
          total-staked-lp: (+ (get total-staked-lp updated-farm-info) lp-amount),
          last-reward-block: (get last-reward-block updated-farm-info),
          accumulated-reward-per-share: accumulated-reward-per-share
        }
      )
      (ok lp-amount)
    )
  )
)

(define-public (unstake-lp (farm-id uint) (lp-amount uint))
  (let (
    (farm-info (unwrap! (map-get? yield-farms { farm-id: farm-id }) ERR_NO_FARM_FOUND))
    (pool-id (get pool-id farm-info))
    (stake-info (unwrap! (map-get? farm-stakes { user: tx-sender, farm-id: farm-id }) ERR_NO_FARM_FOUND))
    (staked-lp (get lp-amount stake-info))
    (current-user-lp (default-to u0 (get liquidity-tokens (map-get? user-liquidity { user: tx-sender, pool-id: pool-id }))))
  )
    (asserts! (> lp-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= staked-lp lp-amount) ERR_INSUFFICIENT_LIQUIDITY)
    (try! (update-farm-rewards farm-id))
    (let (
      (updated-farm-info (unwrap! (map-get? yield-farms { farm-id: farm-id }) ERR_NO_FARM_FOUND))
      (pending-rewards (calculate-farm-rewards tx-sender farm-id))
      (accumulated-reward-per-share (get accumulated-reward-per-share updated-farm-info))
      (new-reward-debt (/ (* (- staked-lp lp-amount) accumulated-reward-per-share) u1000000))
    )
      (if (is-eq staked-lp lp-amount)
        (map-delete farm-stakes { user: tx-sender, farm-id: farm-id })
        (map-set farm-stakes
          { user: tx-sender, farm-id: farm-id }
          {
            lp-amount: (- staked-lp lp-amount),
            reward-debt: new-reward-debt,
            entry-block: (get entry-block stake-info)
          }
        )
      )
      (map-set user-liquidity
        { user: tx-sender, pool-id: pool-id }
        { liquidity-tokens: (+ current-user-lp lp-amount) }
      )
      (map-set yield-farms
        { farm-id: farm-id }
        {
          pool-id: pool-id,
          reward-per-block: (get reward-per-block updated-farm-info),
          total-staked-lp: (- (get total-staked-lp updated-farm-info) lp-amount),
          last-reward-block: (get last-reward-block updated-farm-info),
          accumulated-reward-per-share: accumulated-reward-per-share
        }
      )
      (mint-tokens tx-sender "FARM-RWD" pending-rewards)
      (ok lp-amount)
    )
  )
)

(define-public (harvest-farm-rewards (farm-id uint))
  (let (
    (stake-info (unwrap! (map-get? farm-stakes { user: tx-sender, farm-id: farm-id }) ERR_NO_FARM_FOUND))
  )
    (try! (update-farm-rewards farm-id))
    (let (
      (pending-rewards (calculate-farm-rewards tx-sender farm-id))
      (farm-info (unwrap! (map-get? yield-farms { farm-id: farm-id }) ERR_NO_FARM_FOUND))
      (accumulated-reward-per-share (get accumulated-reward-per-share farm-info))
      (lp-amount (get lp-amount stake-info))
      (new-reward-debt (/ (* lp-amount accumulated-reward-per-share) u1000000))
    )
      (asserts! (> pending-rewards u0) ERR_INVALID_AMOUNT)
      (map-set farm-stakes
        { user: tx-sender, farm-id: farm-id }
        {
          lp-amount: lp-amount,
          reward-debt: new-reward-debt,
          entry-block: (get entry-block stake-info)
        }
      )
      (mint-tokens tx-sender "FARM-RWD" pending-rewards)
      (ok pending-rewards)
    )
  )
)

(define-public (flash-loan (pool-id uint) (token (string-ascii 10)) (amount uint))
  (let (
    (pool-balance (get-pool-balance pool-id token))
    (fee-amount (/ (* amount (var-get flash-loan-fee)) u1000))
    (loan-key { user: tx-sender, pool-id: pool-id, token: token })
  )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= pool-balance amount) ERR_INSUFFICIENT_POOL_BALANCE)
    (asserts! (is-none (map-get? flash-loan-balances loan-key)) ERR_FLASH_LOAN_NOT_REPAID)
    (map-set flash-loan-balances
      loan-key
      { borrowed-amount: amount, fee-amount: fee-amount }
    )
    (try! (update-pool-balance pool-id token (- pool-balance amount)))
    (mint-tokens tx-sender token amount)
    (ok amount)
  )
)

(define-public (repay-flash-loan (pool-id uint) (token (string-ascii 10)))
  (let (
    (loan-key { user: tx-sender, pool-id: pool-id, token: token })
    (loan-info (unwrap! (map-get? flash-loan-balances loan-key) ERR_FLASH_LOAN_NOT_REPAID))
    (borrowed-amount (get borrowed-amount loan-info))
    (fee-amount (get fee-amount loan-info))
    (total-repay (+ borrowed-amount fee-amount))
    (current-pool-balance (get-pool-balance pool-id token))
  )
    (try! (burn-tokens tx-sender token total-repay))
    (try! (update-pool-balance pool-id token (+ current-pool-balance borrowed-amount)))
    (map-delete flash-loan-balances loan-key)
    (let (
      (current-fees (unwrap! (map-get? pool-fees { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
    )
      (if (is-eq token "TOKEN-A")
        (map-set pool-fees
          { pool-id: pool-id }
          {
            accumulated-fees-a: (+ (get accumulated-fees-a current-fees) fee-amount),
            accumulated-fees-b: (get accumulated-fees-b current-fees)
          }
        )
        (map-set pool-fees
          { pool-id: pool-id }
          {
            accumulated-fees-a: (get accumulated-fees-a current-fees),
            accumulated-fees-b: (+ (get accumulated-fees-b current-fees) fee-amount)
          }
        )
      )
    )
    (ok total-repay)
  )
)

(define-read-only (get-flash-loan-info (user principal) (pool-id uint) (token (string-ascii 10)))
  (map-get? flash-loan-balances { user: user, pool-id: pool-id, token: token })
)

(define-read-only (get-available-flash-loan (pool-id uint) (token (string-ascii 10)))
  (get-pool-balance pool-id token)
)

(define-public (create-proposal (title (string-ascii 50)) (description (string-ascii 200)) (parameter (string-ascii 20)) (new-value uint))
  (let (
    (proposal-id (+ (var-get proposal-counter) u1))
    (voter-power (get-voting-power tx-sender))
    (start-block stacks-block-height)
    (end-block (+ start-block (var-get voting-period)))
  )
    (asserts! (> voter-power u0) ERR_NOT_AUTHORIZED)
    (map-set governance-proposals
      { proposal-id: proposal-id }
      {
        title: title,
        description: description,
        proposer: tx-sender,
        parameter: parameter,
        new-value: new-value,
        votes-for: u0,
        votes-against: u0,
        start-block: start-block,
        end-block: end-block,
        executed: false
      }
    )
    (var-set proposal-counter proposal-id)
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (support bool))
  (let (
    (proposal (unwrap! (map-get? governance-proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
    (voter-power (get-voting-power tx-sender))
    (vote-key { proposal-id: proposal-id, voter: tx-sender })
    (current-block stacks-block-height)
  )
    (asserts! (> voter-power u0) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (map-get? proposal-votes vote-key)) ERR_ALREADY_VOTED)
    (asserts! (< current-block (get end-block proposal)) ERR_VOTING_ENDED)
    (map-set proposal-votes
      vote-key
      { vote: support, voting-power: voter-power }
    )
    (if support
      (map-set governance-proposals
        { proposal-id: proposal-id }
        {
          title: (get title proposal),
          description: (get description proposal),
          proposer: (get proposer proposal),
          parameter: (get parameter proposal),
          new-value: (get new-value proposal),
          votes-for: (+ (get votes-for proposal) voter-power),
          votes-against: (get votes-against proposal),
          start-block: (get start-block proposal),
          end-block: (get end-block proposal),
          executed: (get executed proposal)
        }
      )
      (map-set governance-proposals
        { proposal-id: proposal-id }
        {
          title: (get title proposal),
          description: (get description proposal),
          proposer: (get proposer proposal),
          parameter: (get parameter proposal),
          new-value: (get new-value proposal),
          votes-for: (get votes-for proposal),
          votes-against: (+ (get votes-against proposal) voter-power),
          start-block: (get start-block proposal),
          end-block: (get end-block proposal),
          executed: (get executed proposal)
        }
      )
    )
    (ok true)
  )
)

(define-public (execute-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? governance-proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
    (current-block stacks-block-height)
    (votes-for (get votes-for proposal))
    (votes-against (get votes-against proposal))
    (total-votes (+ votes-for votes-against))
  )
    (asserts! (>= current-block (get end-block proposal)) ERR_VOTING_ENDED)
    (asserts! (not (get executed proposal)) ERR_PROPOSAL_ALREADY_EXECUTED)
    (asserts! (> total-votes u0) ERR_PROPOSAL_NOT_PASSED)
    (asserts! (> votes-for votes-against) ERR_PROPOSAL_NOT_PASSED)
    (try! (execute-parameter-change (get parameter proposal) (get new-value proposal)))
    (map-set governance-proposals
      { proposal-id: proposal-id }
      {
        title: (get title proposal),
        description: (get description proposal),
        proposer: (get proposer proposal),
        parameter: (get parameter proposal),
        new-value: (get new-value proposal),
        votes-for: votes-for,
        votes-against: votes-against,
        start-block: (get start-block proposal),
        end-block: (get end-block proposal),
        executed: true
      }
    )
    (ok true)
  )
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? governance-proposals { proposal-id: proposal-id })
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-proposal-status (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? governance-proposals { proposal-id: proposal-id }) (err u0)))
    (current-block stacks-block-height)
    (votes-for (get votes-for proposal))
    (votes-against (get votes-against proposal))
    (end-block (get end-block proposal))
  )
    (ok {
      proposal-id: proposal-id,
      votes-for: votes-for,
      votes-against: votes-against,
      total-votes: (+ votes-for votes-against),
      is-active: (< current-block end-block),
      is-passed: (> votes-for votes-against),
      executed: (get executed proposal),
      blocks-remaining: (if (< current-block end-block) (- end-block current-block) u0)
    })
  )
)

(define-public (register-with-referral (referrer principal))
  (let (
    (existing-referral (map-get? referrals { referee: tx-sender }))
    (referrer-stake (map-get? stakes { staker: referrer }))
  )
    (asserts! (is-none existing-referral) ERR_ALREADY_REFERRED)
    (asserts! (not (is-eq referrer tx-sender)) ERR_INVALID_REFERRER)
    (asserts! (is-some referrer-stake) ERR_INVALID_REFERRER)
    (map-set referrals
      { referee: tx-sender }
      { referrer: referrer, joined-block: stacks-block-height }
    )
    (let (
      (current-earnings (default-to { total-earned: u0, total-referrals: u0 } 
                        (map-get? referral-earnings { referrer: referrer })))
    )
      (map-set referral-earnings
        { referrer: referrer }
        {
          total-earned: (get total-earned current-earnings),
          total-referrals: (+ (get total-referrals current-earnings) u1)
        }
      )
    )
    (ok true)
  )
)

(define-read-only (get-referral-info (user principal))
  (map-get? referrals { referee: user })
)

(define-read-only (get-referrer-earnings (referrer principal))
  (map-get? referral-earnings { referrer: referrer })
)

(define-read-only (get-referral-stats (user principal))
  (let (
    (as-referee (map-get? referrals { referee: user }))
    (as-referrer (default-to { total-earned: u0, total-referrals: u0 } 
                  (map-get? referral-earnings { referrer: user })))
  )
    (ok {
      has-referrer: (is-some as-referee),
      referrals-count: (get total-referrals as-referrer),
      total-earned: (get total-earned as-referrer),
      referral-rate: (var-get referral-reward-rate)
    })
  )
)

(define-public (claim-pool-fees (pool-id uint))
  (let (
    (pool-info (unwrap! (map-get? liquidity-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
    (fees-info (unwrap! (map-get? pool-fees { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
    (creator (get creator pool-info))
    (reserve-a (get token-a-reserve pool-info))
    (reserve-b (get token-b-reserve pool-info))
    (fee-a (get accumulated-fees-a fees-info))
    (fee-b (get accumulated-fees-b fees-info))
    (total-fees (+ fee-a fee-b))
    (protocol-rate (var-get protocol-fee))
    (protocol-share-a (/ (* fee-a protocol-rate) u1000))
    (protocol-share-b (/ (* fee-b protocol-rate) u1000))
    (creator-share-a (- fee-a protocol-share-a))
    (creator-share-b (- fee-b protocol-share-b))
  )
    (asserts! (is-eq tx-sender creator) ERR_NOT_AUTHORIZED)
    (asserts! (> total-fees u0) ERR_INVALID_AMOUNT)
    (asserts! (>= reserve-a fee-a) ERR_INSUFFICIENT_POOL_BALANCE)
    (asserts! (>= reserve-b fee-b) ERR_INSUFFICIENT_POOL_BALANCE)
    (map-set pool-fees
      { pool-id: pool-id }
      { accumulated-fees-a: u0, accumulated-fees-b: u0 }
    )
    (map-set liquidity-pools
      { pool-id: pool-id }
      {
        token-a-reserve: (- reserve-a fee-a),
        token-b-reserve: (- reserve-b fee-b),
        total-liquidity: (get total-liquidity pool-info),
        creator: creator,
        fee-rate: (get fee-rate pool-info)
      }
    )
    (mint-tokens tx-sender "TOKEN-A" creator-share-a)
    (mint-tokens tx-sender "TOKEN-B" creator-share-b)
    (mint-tokens CONTRACT_OWNER "TOKEN-A" protocol-share-a)
    (mint-tokens CONTRACT_OWNER "TOKEN-B" protocol-share-b)
    (ok { creator-a: creator-share-a, creator-b: creator-share-b, protocol-a: protocol-share-a, protocol-b: protocol-share-b })
  )
)
