(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_REENTRANCY_DETECTED (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_TRANSFER_FAILED (err u104))
(define-constant ERR_ALREADY_INITIALIZED (err u105))
(define-constant ERR_NOT_INITIALIZED (err u106))
(define-constant ERR_WITHDRAWAL_DELAY_ACTIVE (err u107))
(define-constant ERR_DAILY_LIMIT_EXCEEDED (err u108))
(define-constant ERR_INSUFFICIENT_APPROVERS (err u109))
(define-constant ERR_ALREADY_APPROVED (err u110))
(define-constant ERR_WITHDRAWAL_REQUEST_NOT_FOUND (err u111))
(define-constant ERR_WITHDRAWAL_ALREADY_EXECUTED (err u112))
(define-constant ERR_UNAUTHORIZED_APPROVER (err u113))
(define-constant ERR_ACCOUNT_STILL_ACTIVE (err u114))
(define-constant ERR_NO_BENEFICIARY_SET (err u115))
(define-constant ERR_NOT_BENEFICIARY (err u116))
(define-constant DEFAULT_WITHDRAWAL_DELAY u144)
(define-constant DEFAULT_DAILY_LIMIT u1000000)
(define-constant DEFAULT_MULTISIG_THRESHOLD u2)
(define-constant DEFAULT_MULTISIG_AMOUNT_THRESHOLD u500000)
(define-constant DEFAULT_INACTIVITY_PERIOD u4320)
(define-constant BLOCKS_PER_DAY u144)

(define-data-var contract-initialized bool false)
(define-data-var total-deposits uint u0)
(define-data-var total-withdrawals uint u0)
(define-data-var emergency-stop bool false)
(define-data-var withdrawal-delay uint DEFAULT_WITHDRAWAL_DELAY)
(define-data-var daily-withdrawal-limit uint DEFAULT_DAILY_LIMIT)
(define-data-var multisig-threshold uint DEFAULT_MULTISIG_THRESHOLD)
(define-data-var multisig-amount-threshold uint DEFAULT_MULTISIG_AMOUNT_THRESHOLD)
(define-data-var withdrawal-request-nonce uint u0)
(define-data-var inactivity-period uint DEFAULT_INACTIVITY_PERIOD)

(define-map user-balances principal uint)
(define-map withdrawal-locks principal bool)
(define-map user-deposit-count principal uint)
(define-map user-withdrawal-count principal uint)
(define-map user-last-deposit-time principal uint)
(define-map user-daily-withdrawn principal uint)
(define-map user-daily-reset-time principal uint)
(define-map withdrawal-requests uint {user: principal, amount: uint, approvals-count: uint, executed: bool, created-at: uint})
(define-map withdrawal-approvers {request-id: uint, approver: principal} bool)
(define-map authorized-approvers principal bool)
(define-map account-beneficiaries principal principal)
(define-map last-activity principal uint)

(define-private (is-contract-caller)
  (if (is-eq contract-caller tx-sender)
      (ok true)
      ERR_UNAUTHORIZED))

(define-private (check-reentrancy (user principal))
  (match (map-get? withdrawal-locks user)
    locked (if locked ERR_REENTRANCY_DETECTED (ok true))
    (ok true)))

(define-private (set-withdrawal-lock (user principal) (locked bool))
  (map-set withdrawal-locks user locked))

(define-private (get-user-balance (user principal))
  (default-to u0 (map-get? user-balances user)))

(define-private (set-user-balance (user principal) (amount uint))
  (map-set user-balances user amount))

(define-private (increment-deposit-count (user principal))
  (let ((current-count (default-to u0 (map-get? user-deposit-count user))))
    (map-set user-deposit-count user (+ current-count u1))))

(define-private (increment-withdrawal-count (user principal))
  (let ((current-count (default-to u0 (map-get? user-withdrawal-count user))))
    (map-set user-withdrawal-count user (+ current-count u1))))

(define-private (update-total-deposits (amount uint))
  (var-set total-deposits (+ (var-get total-deposits) amount)))

(define-private (update-total-withdrawals (amount uint))
  (var-set total-withdrawals (+ (var-get total-withdrawals) amount)))

(define-private (validate-amount (amount uint))
  (if (> amount u0) (ok true) ERR_INVALID_AMOUNT))

(define-private (check-emergency-stop)
  (if (var-get emergency-stop) ERR_UNAUTHORIZED (ok true)))

(define-private (check-withdrawal-delay (user principal))
  (let ((last-deposit-time (default-to u0 (map-get? user-last-deposit-time user)))
        (current-block-height burn-block-height)
        (delay-period (var-get withdrawal-delay)))
    (if (> (+ last-deposit-time delay-period) current-block-height)
        ERR_WITHDRAWAL_DELAY_ACTIVE
        (ok true))))

(define-private (update-last-deposit-time (user principal))
  (map-set user-last-deposit-time user burn-block-height))

(define-private (get-daily-start-block (current-block uint))
  (let ((days-passed (/ current-block BLOCKS_PER_DAY)))
    (* days-passed BLOCKS_PER_DAY)))

(define-private (check-daily-limit (user principal) (amount uint))
  (let ((current-block burn-block-height)
        (daily-start (get-daily-start-block current-block))
        (last-reset (default-to u0 (map-get? user-daily-reset-time user)))
        (current-withdrawn (if (>= last-reset daily-start)
                             (default-to u0 (map-get? user-daily-withdrawn user))
                             u0))
        (daily-limit (var-get daily-withdrawal-limit)))
    (if (> (+ current-withdrawn amount) daily-limit)
        ERR_DAILY_LIMIT_EXCEEDED
        (ok true))))

(define-private (update-daily-withdrawal (user principal) (amount uint))
  (let ((current-block burn-block-height)
        (daily-start (get-daily-start-block current-block))
        (last-reset (default-to u0 (map-get? user-daily-reset-time user)))
        (current-withdrawn (if (>= last-reset daily-start)
                             (default-to u0 (map-get? user-daily-withdrawn user))
                             u0)))
    (map-set user-daily-withdrawn user (+ current-withdrawn amount))
    (map-set user-daily-reset-time user current-block)))

(define-private (requires-multisig (amount uint))
  (>= amount (var-get multisig-amount-threshold)))

(define-private (get-next-request-id)
  (let ((current-nonce (var-get withdrawal-request-nonce)))
    (var-set withdrawal-request-nonce (+ current-nonce u1))
    (+ current-nonce u1)))

(define-private (update-activity (user principal))
  (map-set last-activity user burn-block-height))

(define-private (is-account-inactive (account principal))
  (let ((last-active (default-to u0 (map-get? last-activity account)))
        (current-block burn-block-height)
        (inactivity-threshold (var-get inactivity-period)))
    (>= (- current-block last-active) inactivity-threshold)))

(define-private (perform-withdrawal-transfer (recipient principal) (amount uint))
  (as-contract (stx-transfer? amount tx-sender recipient)))

(define-private (safe-withdraw-internal (user principal) (amount uint))
  (begin
    (try! (check-reentrancy user))
    (try! (validate-amount amount))
    (try! (check-emergency-stop))
    (try! (check-withdrawal-delay user))
    (try! (check-daily-limit user amount))
    (try! (is-contract-caller))
    
    (let ((user-balance (get-user-balance user)))
      (asserts! (>= user-balance amount) ERR_INSUFFICIENT_BALANCE)
      
      (set-withdrawal-lock user true)
      
      (set-user-balance user (- user-balance amount))
      (update-total-withdrawals amount)
      (increment-withdrawal-count user)
      (update-daily-withdrawal user amount)
      
      (match (perform-withdrawal-transfer user amount)
        success (begin
          (set-withdrawal-lock user false)
          (ok amount))
        error (begin
          (set-user-balance user user-balance)
          (var-set total-withdrawals (- (var-get total-withdrawals) amount))
          (let ((current-block burn-block-height)
                (daily-start (get-daily-start-block current-block))
                (last-reset (default-to u0 (map-get? user-daily-reset-time user)))
                (current-withdrawn (if (>= last-reset daily-start)
                                     (default-to u0 (map-get? user-daily-withdrawn user))
                                     u0)))
            (map-set user-daily-withdrawn user (- current-withdrawn amount)))
          (set-withdrawal-lock user false)
          ERR_TRANSFER_FAILED)))))

(define-public (initialize-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (not (var-get contract-initialized)) ERR_ALREADY_INITIALIZED)
    (var-set contract-initialized true)
    (ok true)))

(define-public (deposit (amount uint))
  (begin
    (asserts! (var-get contract-initialized) ERR_NOT_INITIALIZED)
    (try! (validate-amount amount))
    (try! (check-emergency-stop))
    (try! (is-contract-caller))
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (let ((current-balance (get-user-balance tx-sender)))
      (set-user-balance tx-sender (+ current-balance amount))
      (update-total-deposits amount)
      (increment-deposit-count tx-sender)
      (update-last-deposit-time tx-sender)
      (update-activity tx-sender)
      (ok amount))))

(define-public (withdraw (amount uint))
  (if (requires-multisig amount)
      (request-multisig-withdrawal amount)
      (safe-withdraw-internal tx-sender amount)))

(define-public (emergency-withdraw)
  (begin
    (asserts! (var-get contract-initialized) ERR_NOT_INITIALIZED)
    (try! (is-contract-caller))
    
    (let ((user-balance (get-user-balance tx-sender)))
      (asserts! (> user-balance u0) ERR_INSUFFICIENT_BALANCE)
      (safe-withdraw-internal tx-sender user-balance))))

(define-public (partial-withdraw (percentage uint))
  (begin
    (asserts! (var-get contract-initialized) ERR_NOT_INITIALIZED)
    (asserts! (and (> percentage u0) (<= percentage u100)) ERR_INVALID_AMOUNT)
    (try! (is-contract-caller))
    
    (let ((user-balance (get-user-balance tx-sender))
          (withdraw-amount (/ (* user-balance percentage) u100)))
      (asserts! (> withdraw-amount u0) ERR_INSUFFICIENT_BALANCE)
      (safe-withdraw-internal tx-sender withdraw-amount))))

(define-public (transfer-balance (to principal) (amount uint))
  (begin
    (asserts! (var-get contract-initialized) ERR_NOT_INITIALIZED)
    (try! (validate-amount amount))
    (try! (check-emergency-stop))
    (try! (is-contract-caller))
    
    (let ((from tx-sender)
          (from-balance (get-user-balance tx-sender))
          (to-balance (get-user-balance to)))
      (asserts! (>= from-balance amount) ERR_INSUFFICIENT_BALANCE)
      (set-user-balance from (- from-balance amount))
      (set-user-balance to (+ to-balance amount))
      (update-activity from)
      (ok amount))))

(define-public (set-emergency-stop (stop bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set emergency-stop stop)
    (ok stop)))

(define-public (set-withdrawal-delay (delay uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set withdrawal-delay delay)
    (ok delay)))

(define-public (set-daily-withdrawal-limit (limit uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set daily-withdrawal-limit limit)
    (ok limit)))

(define-public (request-multisig-withdrawal (amount uint))
  (begin
    (asserts! (var-get contract-initialized) ERR_NOT_INITIALIZED)
    (try! (validate-amount amount))
    (try! (check-emergency-stop))
    (try! (is-contract-caller))
    
    (let ((user-balance (get-user-balance tx-sender))
          (request-id (get-next-request-id)))
      (asserts! (>= user-balance amount) ERR_INSUFFICIENT_BALANCE)
      
      (map-set withdrawal-requests request-id {
        user: tx-sender,
        amount: amount,
        approvals-count: u0,
        executed: false,
        created-at: burn-block-height
      })
      (ok request-id))))

(define-public (approve-withdrawal-request (request-id uint))
  (begin
    (asserts! (var-get contract-initialized) ERR_NOT_INITIALIZED)
    (asserts! (default-to false (map-get? authorized-approvers tx-sender)) ERR_UNAUTHORIZED_APPROVER)
    
    (match (map-get? withdrawal-requests request-id)
      request-data (begin
        (asserts! (not (get executed request-data)) ERR_WITHDRAWAL_ALREADY_EXECUTED)
        (asserts! (not (default-to false (map-get? withdrawal-approvers {request-id: request-id, approver: tx-sender}))) ERR_ALREADY_APPROVED)
        
        (map-set withdrawal-approvers {request-id: request-id, approver: tx-sender} true)
        (map-set withdrawal-requests request-id (merge request-data {approvals-count: (+ (get approvals-count request-data) u1)}))
        (ok request-id))
      ERR_WITHDRAWAL_REQUEST_NOT_FOUND)))

(define-public (execute-approved-withdrawal (request-id uint))
  (begin
    (asserts! (var-get contract-initialized) ERR_NOT_INITIALIZED)
    (try! (check-emergency-stop))
    
    (match (map-get? withdrawal-requests request-id)
      request-data (begin
        (asserts! (not (get executed request-data)) ERR_WITHDRAWAL_ALREADY_EXECUTED)
        (asserts! (>= (get approvals-count request-data) (var-get multisig-threshold)) ERR_INSUFFICIENT_APPROVERS)
        
        (map-set withdrawal-requests request-id (merge request-data {executed: true}))
        (safe-withdraw-internal (get user request-data) (get amount request-data)))
      ERR_WITHDRAWAL_REQUEST_NOT_FOUND)))

(define-public (set-multisig-threshold (threshold uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> threshold u0) ERR_INVALID_AMOUNT)
    (var-set multisig-threshold threshold)
    (ok threshold)))

(define-public (set-multisig-amount-threshold (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set multisig-amount-threshold amount)
    (ok amount)))

(define-public (authorize-approver (approver principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set authorized-approvers approver true)
    (ok approver)))

(define-public (revoke-approver (approver principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set authorized-approvers approver false)
    (ok approver)))

(define-public (set-beneficiary (beneficiary principal))
  (begin
    (asserts! (var-get contract-initialized) ERR_NOT_INITIALIZED)
    (try! (is-contract-caller))
    (map-set account-beneficiaries tx-sender beneficiary)
    (update-activity tx-sender)
    (ok beneficiary)))

(define-public (remove-beneficiary)
  (begin
    (asserts! (var-get contract-initialized) ERR_NOT_INITIALIZED)
    (try! (is-contract-caller))
    (map-delete account-beneficiaries tx-sender)
    (update-activity tx-sender)
    (ok true)))

(define-public (proof-of-life)
  (begin
    (asserts! (var-get contract-initialized) ERR_NOT_INITIALIZED)
    (try! (is-contract-caller))
    (update-activity tx-sender)
    (ok burn-block-height)))

(define-public (recover-inactive-account (account principal))
  (begin
    (asserts! (var-get contract-initialized) ERR_NOT_INITIALIZED)
    (try! (is-contract-caller))
    
    (match (map-get? account-beneficiaries account)
      beneficiary (begin
        (asserts! (is-eq tx-sender beneficiary) ERR_NOT_BENEFICIARY)
        (asserts! (is-account-inactive account) ERR_ACCOUNT_STILL_ACTIVE)
        
        (let ((account-balance (get-user-balance account)))
          (asserts! (> account-balance u0) ERR_INSUFFICIENT_BALANCE)
          (set-user-balance account u0)
          (set-user-balance tx-sender (+ (get-user-balance tx-sender) account-balance))
          (update-activity tx-sender)
          (ok account-balance)))
      ERR_NO_BENEFICIARY_SET)))

(define-public (set-inactivity-period (period uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> period u0) ERR_INVALID_AMOUNT)
    (var-set inactivity-period period)
    (ok period)))

(define-read-only (get-balance (user principal))
  (ok (get-user-balance user)))

(define-read-only (get-contract-balance)
  (ok (stx-get-balance (as-contract tx-sender))))

(define-read-only (get-total-deposits)
  (ok (var-get total-deposits)))

(define-read-only (get-total-withdrawals)
  (ok (var-get total-withdrawals)))

(define-read-only (get-user-stats (user principal))
  (ok {
    balance: (get-user-balance user),
    deposit-count: (default-to u0 (map-get? user-deposit-count user)),
    withdrawal-count: (default-to u0 (map-get? user-withdrawal-count user)),
    is-locked: (default-to false (map-get? withdrawal-locks user))
  }))

(define-read-only (get-contract-stats)
  (ok {
    total-deposits: (var-get total-deposits),
    total-withdrawals: (var-get total-withdrawals),
    contract-balance: (stx-get-balance (as-contract tx-sender)),
    emergency-stop: (var-get emergency-stop),
    initialized: (var-get contract-initialized)
  }))

(define-read-only (is-withdrawal-locked (user principal))
  (ok (default-to false (map-get? withdrawal-locks user))))

(define-read-only (get-net-deposits)
  (ok (- (var-get total-deposits) (var-get total-withdrawals))))

(define-read-only (get-withdrawal-delay)
  (ok (var-get withdrawal-delay)))

(define-read-only (get-withdrawal-eligibility (user principal))
  (let ((last-deposit-time (default-to u0 (map-get? user-last-deposit-time user)))
        (current-block-height burn-block-height)
        (delay-period (var-get withdrawal-delay)))
    (ok {
      last-deposit-time: last-deposit-time,
      current-block-height: current-block-height,
      delay-period: delay-period,
      eligible-at-block: (+ last-deposit-time delay-period),
      is-eligible: (<= (+ last-deposit-time delay-period) current-block-height)
    })))

(define-read-only (get-blocks-until-withdrawal (user principal))
  (let ((last-deposit-time (default-to u0 (map-get? user-last-deposit-time user)))
        (current-block-height burn-block-height)
        (delay-period (var-get withdrawal-delay))
        (eligible-at-block (+ last-deposit-time delay-period)))
    (ok (if (<= eligible-at-block current-block-height)
            u0
            (- eligible-at-block current-block-height)))))

(define-read-only (get-daily-withdrawal-limit)
  (ok (var-get daily-withdrawal-limit)))

(define-read-only (get-daily-withdrawal-status (user principal))
  (let ((current-block burn-block-height)
        (daily-start (get-daily-start-block current-block))
        (last-reset (default-to u0 (map-get? user-daily-reset-time user)))
        (current-withdrawn (if (>= last-reset daily-start)
                             (default-to u0 (map-get? user-daily-withdrawn user))
                             u0))
        (daily-limit (var-get daily-withdrawal-limit)))
    (ok {
      daily-limit: daily-limit,
      current-withdrawn: current-withdrawn,
      remaining-limit: (- daily-limit current-withdrawn),
      reset-at-block: (+ daily-start BLOCKS_PER_DAY)
    })))

(define-read-only (get-user-daily-withdrawn (user principal))
  (let ((current-block burn-block-height)
        (daily-start (get-daily-start-block current-block))
        (last-reset (default-to u0 (map-get? user-daily-reset-time user))))
    (ok (if (>= last-reset daily-start)
            (default-to u0 (map-get? user-daily-withdrawn user))
            u0))))

(define-read-only (get-multisig-threshold)
  (ok (var-get multisig-threshold)))

(define-read-only (get-multisig-amount-threshold)
  (ok (var-get multisig-amount-threshold)))

(define-read-only (get-withdrawal-request (request-id uint))
  (ok (map-get? withdrawal-requests request-id)))

(define-read-only (is-authorized-approver (approver principal))
  (ok (default-to false (map-get? authorized-approvers approver))))

(define-read-only (get-request-approval-status (request-id uint) (approver principal))
  (ok (default-to false (map-get? withdrawal-approvers {request-id: request-id, approver: approver}))))

(define-read-only (get-withdrawal-request-nonce)
  (ok (var-get withdrawal-request-nonce)))

(define-read-only (get-beneficiary (account principal))
  (ok (map-get? account-beneficiaries account)))

(define-read-only (get-last-activity (account principal))
  (ok (default-to u0 (map-get? last-activity account))))

(define-read-only (get-inactivity-period)
  (ok (var-get inactivity-period)))

(define-read-only (get-account-activity-status (account principal))
  (let ((last-active (default-to u0 (map-get? last-activity account)))
        (current-block burn-block-height)
        (inactivity-threshold (var-get inactivity-period))
        (beneficiary (map-get? account-beneficiaries account)))
    (ok {
      last-activity: last-active,
      current-block: current-block,
      inactivity-threshold: inactivity-threshold,
      blocks-inactive: (- current-block last-active),
      is-inactive: (is-account-inactive account),
      has-beneficiary: (is-some beneficiary),
      beneficiary: beneficiary
    })))
