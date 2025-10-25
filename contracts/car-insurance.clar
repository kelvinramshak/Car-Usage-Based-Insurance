(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_POLICY_NOT_FOUND (err u404))
(define-constant ERR_INVALID_TELEMETRY (err u400))
(define-constant ERR_INSUFFICIENT_FUNDS (err u402))
(define-constant ERR_POLICY_EXPIRED (err u403))
(define-constant ERR_CLAIM_EXISTS (err u409))
(define-constant ERR_RENEWAL_NOT_ELIGIBLE (err u410))

(define-data-var next-policy-id uint u1)
(define-data-var next-claim-id uint u1)
(define-data-var base-premium uint u1000000)
(define-data-var renewal-discount-rate uint u10)

(define-map policies 
  { policy-id: uint }
  {
    owner: principal,
    vehicle-id: (string-ascii 20),
    premium: uint,
    balance: uint,
    start-block: uint,
    end-block: uint,
    risk-score: uint,
    total-distance: uint,
    harsh-events: uint,
    active: bool
  }
)

(define-map telemetry-data
  { policy-id: uint, timestamp: uint }
  {
    distance: uint,
    speed: uint,
    harsh-braking: bool,
    harsh-acceleration: bool,
    location-risk: uint
  }
)

(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    amount: uint,
    description: (string-ascii 200),
    timestamp: uint,
    status: (string-ascii 20),
    approved-amount: uint
  }
)

(define-map authorized-devices
  { device-id: (string-ascii 50) }
  { policy-id: uint, authorized: bool }
)

(define-public (create-policy (vehicle-id (string-ascii 20)) (duration-blocks uint))
  (let 
    (
      (policy-id (var-get next-policy-id))
      (premium (var-get base-premium))
    )
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    (map-set policies
      { policy-id: policy-id }
      {
        owner: tx-sender,
        vehicle-id: vehicle-id,
        premium: premium,
        balance: premium,
        start-block: block-height,
        end-block: (+ block-height duration-blocks),
        risk-score: u50,
        total-distance: u0,
        harsh-events: u0,
        active: true
      }
    )
    (var-set next-policy-id (+ policy-id u1))
    (ok policy-id)
  )
)

(define-public (authorize-device (device-id (string-ascii 50)) (policy-id uint))
  (let ((policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND)))
    (asserts! (is-eq tx-sender (get owner policy)) ERR_UNAUTHORIZED)
    (map-set authorized-devices
      { device-id: device-id }
      { policy-id: policy-id, authorized: true }
    )
    (ok true)
  )
)

(define-public (submit-telemetry 
  (device-id (string-ascii 50))
  (distance uint)
  (speed uint)
  (harsh-braking bool)
  (harsh-acceleration bool)
  (location-risk uint)
)
  (let 
    (
      (device-info (unwrap! (map-get? authorized-devices { device-id: device-id }) ERR_UNAUTHORIZED))
      (policy-id (get policy-id device-info))
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (timestamp block-height)
    )
    (asserts! (get authorized device-info) ERR_UNAUTHORIZED)
    (asserts! (get active policy) ERR_POLICY_EXPIRED)
    (asserts! (< block-height (get end-block policy)) ERR_POLICY_EXPIRED)
    (asserts! (<= speed u200) ERR_INVALID_TELEMETRY)
    (asserts! (<= location-risk u100) ERR_INVALID_TELEMETRY)
    
    (map-set telemetry-data
      { policy-id: policy-id, timestamp: timestamp }
      {
        distance: distance,
        speed: speed,
        harsh-braking: harsh-braking,
        harsh-acceleration: harsh-acceleration,
        location-risk: location-risk
      }
    )
    
    (try! (update-risk-score policy-id distance speed harsh-braking harsh-acceleration location-risk))
    (ok true)
  )
)

(define-private (update-risk-score 
  (policy-id uint)
  (distance uint)
  (speed uint)
  (harsh-braking bool)
  (harsh-acceleration bool)
  (location-risk uint)
)
  (let 
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (current-distance (get total-distance policy))
      (current-harsh-events (get harsh-events policy))
      (current-risk-score (get risk-score policy))
      (new-distance (+ current-distance distance))
      (harsh-event-occurred (or harsh-braking harsh-acceleration))
      (new-harsh-events (if harsh-event-occurred (+ current-harsh-events u1) current-harsh-events))
      (speed-penalty (if (> speed u120) u5 u0))
      (location-penalty (if (> location-risk u70) u3 u0))
      (harsh-penalty (if harsh-event-occurred u2 u0))
      (distance-bonus (if (< distance u50) u1 u0))
      (risk-adjustment (+ speed-penalty location-penalty harsh-penalty))
      (new-risk-score (if (> current-risk-score distance-bonus)
                        (+ (- current-risk-score distance-bonus) risk-adjustment)
                        risk-adjustment))
      (capped-risk-score (if (> new-risk-score u100) u100 new-risk-score))
    )
    
    (map-set policies
      { policy-id: policy-id }
      (merge policy {
        total-distance: new-distance,
        harsh-events: new-harsh-events,
        risk-score: capped-risk-score
      })
    )
    (ok capped-risk-score)
  )
)

(define-public (calculate-premium-adjustment (policy-id uint))
  (let 
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (risk-score (get risk-score policy))
      (base (var-get base-premium))
      (adjustment-factor (if (<= risk-score u30) u80
                          (if (<= risk-score u50) u100
                            (if (<= risk-score u70) u120
                              u150))))
      (adjusted-premium (/ (* base adjustment-factor) u100))
    )
    (ok adjusted-premium)
  )
)

(define-public (process-premium-adjustment (policy-id uint))
  (let 
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (current-premium (get premium policy))
      (current-balance (get balance policy))
      (new-premium (unwrap! (calculate-premium-adjustment policy-id) ERR_INVALID_TELEMETRY))
      (premium-diff (if (> new-premium current-premium) 
                      (- new-premium current-premium) 
                      u0))
    )
    (asserts! (is-eq tx-sender (get owner policy)) ERR_UNAUTHORIZED)
    (asserts! (get active policy) ERR_POLICY_EXPIRED)
    
    (if (> premium-diff u0)
      (begin
        (try! (stx-transfer? premium-diff tx-sender (as-contract tx-sender)))
        (map-set policies
          { policy-id: policy-id }
          (merge policy {
            premium: new-premium,
            balance: (+ current-balance premium-diff)
          })
        )
      )
      (map-set policies
        { policy-id: policy-id }
        (merge policy { premium: new-premium })
      )
    )
    (ok new-premium)
  )
)

(define-public (submit-claim (policy-id uint) (amount uint) (description (string-ascii 200)))
  (let 
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (claim-id (var-get next-claim-id))
    )
    (asserts! (is-eq tx-sender (get owner policy)) ERR_UNAUTHORIZED)
    (asserts! (get active policy) ERR_POLICY_EXPIRED)
    (asserts! (<= amount (get balance policy)) ERR_INSUFFICIENT_FUNDS)
    
    (map-set claims
      { claim-id: claim-id }
      {
        policy-id: policy-id,
        claimant: tx-sender,
        amount: amount,
        description: description,
        timestamp: block-height,
        status: "pending",
        approved-amount: u0
      }
    )
    (var-set next-claim-id (+ claim-id u1))
    (ok claim-id)
  )
)

(define-public (approve-claim (claim-id uint) (approved-amount uint))
  (let 
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR_POLICY_NOT_FOUND))
      (policy-id (get policy-id claim))
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status claim) "pending") ERR_CLAIM_EXISTS)
    (asserts! (<= approved-amount (get amount claim)) ERR_INVALID_TELEMETRY)
    
    (try! (as-contract (stx-transfer? approved-amount tx-sender (get claimant claim))))
    
    (map-set claims
      { claim-id: claim-id }
      (merge claim {
        status: "approved",
        approved-amount: approved-amount
      })
    )
    
    (map-set policies
      { policy-id: policy-id }
      (merge policy {
        balance: (- (get balance policy) approved-amount)
      })
    )
    (ok true)
  )
)

(define-public (deactivate-policy (policy-id uint))
  (let ((policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND)))
    (asserts! (is-eq tx-sender (get owner policy)) ERR_UNAUTHORIZED)
    (map-set policies
      { policy-id: policy-id }
      (merge policy { active: false })
    )
    (ok true)
  )
)

(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-telemetry (policy-id uint) (timestamp uint))
  (map-get? telemetry-data { policy-id: policy-id, timestamp: timestamp })
)

(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-device-authorization (device-id (string-ascii 50)))
  (map-get? authorized-devices { device-id: device-id })
)

(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)

(define-private (calculate-renewal-discount (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (risk-score (get risk-score policy))
      (base-discount (var-get renewal-discount-rate))
      (risk-bonus (if (<= risk-score u30) u15
                   (if (<= risk-score u50) u10
                    (if (<= risk-score u70) u5 u0))))
      (total-discount (+ base-discount risk-bonus))
    )
    (ok total-discount)
  )
)

(define-public (renew-policy (policy-id uint) (duration-blocks uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (current-end-block (get end-block policy))
      (discount-percent (unwrap! (calculate-renewal-discount policy-id) ERR_INVALID_TELEMETRY))
      (base (var-get base-premium))
      (discounted-premium (- base (/ (* base discount-percent) u100)))
      (new-end-block (+ current-end-block duration-blocks))
    )
    (asserts! (is-eq tx-sender (get owner policy)) ERR_UNAUTHORIZED)
    (asserts! (get active policy) ERR_POLICY_EXPIRED)
    (asserts! (>= block-height (- current-end-block u1000)) ERR_RENEWAL_NOT_ELIGIBLE)
    (try! (stx-transfer? discounted-premium tx-sender (as-contract tx-sender)))
    (map-set policies
      { policy-id: policy-id }
      (merge policy {
        end-block: new-end-block,
        balance: (+ (get balance policy) discounted-premium),
        premium: discounted-premium
      })
    )
    (ok discounted-premium)
  )
)

(define-read-only (get-renewal-quote (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (discount-percent (unwrap! (calculate-renewal-discount policy-id) ERR_INVALID_TELEMETRY))
      (base (var-get base-premium))
      (discounted-premium (- base (/ (* base discount-percent) u100)))
    )
    (ok { premium: discounted-premium, discount: discount-percent })
  )
)
