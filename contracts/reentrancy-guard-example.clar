(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_REENTRANCY_DETECTED (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_TRANSFER_FAILED (err u104))
(define-constant ERR_ALREADY_INITIALIZED (err u105))
(define-constant ERR_NOT_INITIALIZED (err u106))
(define-constant ERR_WITHDRAWAL_DELAY_ACTIVE (err u107))
(define-constant DEFAULT_WITHDRAWAL_DELAY u144)

(define-data-var contract-initialized bool false)
(define-data-var total-deposits uint u0)
(define-data-var total-withdrawals uint u0)
(define-data-var emergency-stop bool false)
(define-data-var withdrawal-delay uint DEFAULT_WITHDRAWAL_DELAY)

(define-map user-balances principal uint)
(define-map withdrawal-locks principal bool)
(define-map user-deposit-count principal uint)
(define-map user-withdrawal-count principal uint)
(define-map user-last-deposit-time principal uint)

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

(define-private (perform-withdrawal-transfer (recipient principal) (amount uint))
  (as-contract (stx-transfer? amount tx-sender recipient)))

(define-private (safe-withdraw-internal (user principal) (amount uint))
  (begin
    (try! (check-reentrancy user))
    (try! (validate-amount amount))
    (try! (check-emergency-stop))
    (try! (check-withdrawal-delay user))
    (try! (is-contract-caller))
    
    (let ((user-balance (get-user-balance user)))
      (asserts! (>= user-balance amount) ERR_INSUFFICIENT_BALANCE)
      
      (set-withdrawal-lock user true)
      
      (set-user-balance user (- user-balance amount))
      (update-total-withdrawals amount)
      (increment-withdrawal-count user)
      
      (match (perform-withdrawal-transfer user amount)
        success (begin
          (set-withdrawal-lock user false)
          (ok amount))
        error (begin
          (set-user-balance user user-balance)
          (var-set total-withdrawals (- (var-get total-withdrawals) amount))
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
      (ok amount))))

(define-public (withdraw (amount uint))
  (safe-withdraw-internal tx-sender amount))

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


