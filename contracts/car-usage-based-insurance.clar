(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-POLICY-NOT-FOUND (err u101))
(define-constant ERR-INVALID-AMOUNT (err u102))
(define-constant ERR-POLICY-EXPIRED (err u103))
(define-constant ERR-INSUFFICIENT-BALANCE (err u104))
(define-constant ERR-INVALID-TELEMETRY (err u105))
(define-constant ERR-CLAIM-EXISTS (err u106))
(define-constant ERR-CLAIM-NOT-FOUND (err u107))
(define-constant ERR-INVALID-RISK-SCORE (err u108))
(define-constant ERR-INVALID-REFERRAL (err u109))
(define-constant ERR-SELF-REFERRAL (err u110))

(define-data-var contract-owner principal tx-sender)
(define-data-var policy-counter uint u0)
(define-data-var claim-counter uint u0)
(define-data-var base-premium uint u1000)
(define-data-var referral-reward-percent uint u10)
(define-data-var max-referral-discount uint u500)

(define-map policies
  { policy-id: uint }
  {
    holder: principal,
    vehicle-id: (string-ascii 20),
    premium: uint,
    balance: uint,
    risk-score: uint,
    miles-driven: uint,
    harsh-events: uint,
    speed-violations: uint,
    created-at: uint,
    expires-at: uint,
    active: bool
  })

(define-map telemetry-data
  { vehicle-id: (string-ascii 20), timestamp: uint }
  {
    policy-id: uint,
    miles: uint,
    avg-speed: uint,
    harsh-braking: uint,
    harsh-acceleration: uint,
    speed-violations: uint,
    night-driving: uint,
    submitted-by: principal
  })

(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    amount: uint,
    description: (string-ascii 100),
    status: (string-ascii 20),
    created-at: uint,
    processed-at: (optional uint)
  })

(define-map iot-devices
  { device-id: (string-ascii 30) }
  {
    vehicle-id: (string-ascii 20),
    policy-id: uint,
    authorized: bool,
    last-ping: uint
  })

(define-map referrals
  { referrer-policy-id: uint }
  {
    total-referrals: uint,
    total-rewards: uint,
    active-referrals: uint
  })

(define-map referral-links
  { referred-policy-id: uint }
  {
    referrer-policy-id: uint,
    reward-given: uint,
    created-at: uint
  })

(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner)))

(define-private (calculate-risk-score (miles uint) (harsh-events uint) (speed-violations uint))
  (let (
    (miles-factor (if (> miles u1000) u30 (if (> miles u500) u20 u10)))
    (harsh-factor (* harsh-events u15))
    (speed-factor (* speed-violations u25))
  )
  (+ miles-factor harsh-factor speed-factor)))

(define-private (calculate-dynamic-premium (base uint) (risk-score uint))
  (let ((adjustment (if (> risk-score u100) (/ (* base risk-score) u100) base)))
    (if (> adjustment u5000) u5000 adjustment)))

(define-private (get-policy-by-id (policy-id uint))
  (map-get? policies { policy-id: policy-id }))

(define-private (policy-exists (policy-id uint))
  (is-some (get-policy-by-id policy-id)))

(define-private (is-policy-active (policy-id uint))
  (match (get-policy-by-id policy-id)
    policy-data (and (get active policy-data) (> (get expires-at policy-data) stacks-block-height))
    false))

(define-private (is-policy-holder (policy-id uint) (user principal))
  (match (get-policy-by-id policy-id)
    policy-data (is-eq (get holder policy-data) user)
    false))

(define-public (create-policy (vehicle-id (string-ascii 20)))
  (let (
    (policy-id (+ (var-get policy-counter) u1))
    (initial-premium (var-get base-premium))
  )
  (asserts! (> (len vehicle-id) u0) ERR-INVALID-AMOUNT)
  (var-set policy-counter policy-id)
  (map-set policies
    { policy-id: policy-id }
    {
      holder: tx-sender,
      vehicle-id: vehicle-id,
      premium: initial-premium,
      balance: u0,
      risk-score: u50,
      miles-driven: u0,
      harsh-events: u0,
      speed-violations: u0,
      created-at: stacks-block-height,
      expires-at: (+ stacks-block-height u52560),
      active: true
    })
  (ok policy-id)))

(define-public (pay-premium (policy-id uint) (amount uint))
  (let ((policy-data (unwrap! (get-policy-by-id policy-id) ERR-POLICY-NOT-FOUND)))
    (asserts! (is-policy-holder policy-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get active policy-data) ERR-POLICY-EXPIRED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (map-set policies
      { policy-id: policy-id }
      (merge policy-data { balance: (+ (get balance policy-data) amount) }))
    (ok true)))

(define-public (register-iot-device (device-id (string-ascii 30)) (vehicle-id (string-ascii 20)) (policy-id uint))
  (let ((policy-data (unwrap! (get-policy-by-id policy-id) ERR-POLICY-NOT-FOUND)))
    (asserts! (is-policy-holder policy-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get vehicle-id policy-data) vehicle-id) ERR-INVALID-TELEMETRY)
    (map-set iot-devices
      { device-id: device-id }
      {
        vehicle-id: vehicle-id,
        policy-id: policy-id,
        authorized: true,
        last-ping: stacks-block-height
      })
    (ok true)))

(define-public (submit-telemetry 
  (device-id (string-ascii 30))
  (miles uint) 
  (avg-speed uint) 
  (harsh-braking uint) 
  (harsh-acceleration uint) 
  (speed-violations uint) 
  (night-driving uint))
  (let (
    (device-data (unwrap! (map-get? iot-devices { device-id: device-id }) ERR-INVALID-TELEMETRY))
    (policy-id (get policy-id device-data))
    (vehicle-id (get vehicle-id device-data))
    (policy-data (unwrap! (get-policy-by-id policy-id) ERR-POLICY-NOT-FOUND))
  )
  (asserts! (get authorized device-data) ERR-NOT-AUTHORIZED)
  (asserts! (is-policy-active policy-id) ERR-POLICY-EXPIRED)
  (map-set telemetry-data
    { vehicle-id: vehicle-id, timestamp: stacks-block-height }
    {
      policy-id: policy-id,
      miles: miles,
      avg-speed: avg-speed,
      harsh-braking: harsh-braking,
      harsh-acceleration: harsh-acceleration,
      speed-violations: speed-violations,
      night-driving: night-driving,
      submitted-by: tx-sender
    })
  (map-set iot-devices
    { device-id: device-id }
    (merge device-data { last-ping: stacks-block-height }))
  (ok true)))

(define-public (update-risk-assessment (policy-id uint))
  (let (
    (policy-data (unwrap! (get-policy-by-id policy-id) ERR-POLICY-NOT-FOUND))
    (total-miles (get miles-driven policy-data))
    (total-harsh (get harsh-events policy-data))
    (total-violations (get speed-violations policy-data))
    (new-risk-score (calculate-risk-score total-miles total-harsh total-violations))
    (new-premium (calculate-dynamic-premium (var-get base-premium) new-risk-score))
  )
  (asserts! (is-policy-active policy-id) ERR-POLICY-EXPIRED)
  (map-set policies
    { policy-id: policy-id }
    (merge policy-data { 
      risk-score: new-risk-score,
      premium: new-premium
    }))
  (ok new-premium)))

(define-public (process-telemetry-batch (policy-id uint) (miles uint) (harsh-events uint) (violations uint))
  (let ((policy-data (unwrap! (get-policy-by-id policy-id) ERR-POLICY-NOT-FOUND)))
    (asserts! (or (is-contract-owner) (is-policy-holder policy-id tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-policy-active policy-id) ERR-POLICY-EXPIRED)
    (map-set policies
      { policy-id: policy-id }
      (merge policy-data {
        miles-driven: (+ (get miles-driven policy-data) miles),
        harsh-events: (+ (get harsh-events policy-data) harsh-events),
        speed-violations: (+ (get speed-violations policy-data) violations)
      }))
    (try! (update-risk-assessment policy-id))
    (ok true)))

(define-public (file-claim (policy-id uint) (amount uint) (description (string-ascii 100)))
  (let (
    (claim-id (+ (var-get claim-counter) u1))
    (policy-data (unwrap! (get-policy-by-id policy-id) ERR-POLICY-NOT-FOUND))
  )
  (asserts! (is-policy-holder policy-id tx-sender) ERR-NOT-AUTHORIZED)
  (asserts! (is-policy-active policy-id) ERR-POLICY-EXPIRED)
  (asserts! (> amount u0) ERR-INVALID-AMOUNT)
  (asserts! (>= (get balance policy-data) amount) ERR-INSUFFICIENT-BALANCE)
  (var-set claim-counter claim-id)
  (map-set claims
    { claim-id: claim-id }
    {
      policy-id: policy-id,
      claimant: tx-sender,
      amount: amount,
      description: description,
      status: "pending",
      created-at: stacks-block-height,
      processed-at: none
    })
  (ok claim-id)))

(define-public (process-claim (claim-id uint) (approve bool))
  (let ((claim-data (unwrap! (map-get? claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND)))
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status claim-data) "pending") ERR-CLAIM-EXISTS)
    (if approve
      (let (
        (policy-id (get policy-id claim-data))
        (amount (get amount claim-data))
        (policy-data (unwrap! (get-policy-by-id policy-id) ERR-POLICY-NOT-FOUND))
      )
      (map-set policies
        { policy-id: policy-id }
        (merge policy-data { balance: (- (get balance policy-data) amount) }))
      (map-set claims
        { claim-id: claim-id }
        (merge claim-data { status: "approved", processed-at: (some stacks-block-height) }))
      (ok true))
      (begin
        (map-set claims
          { claim-id: claim-id }
          (merge claim-data { status: "rejected", processed-at: (some stacks-block-height) }))
        (ok false)))))

(define-public (set-base-premium (new-premium uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> new-premium u0) ERR-INVALID-AMOUNT)
    (var-set base-premium new-premium)
    (ok true)))

(define-public (create-policy-with-referral (vehicle-id (string-ascii 20)) (referrer-policy-id uint))
  (let (
    (policy-id (+ (var-get policy-counter) u1))
    (initial-premium (var-get base-premium))
    (referrer-data (unwrap! (get-policy-by-id referrer-policy-id) ERR-INVALID-REFERRAL))
    (reward-amount (/ (* initial-premium (var-get referral-reward-percent)) u100))
    (capped-reward (if (> reward-amount (var-get max-referral-discount)) (var-get max-referral-discount) reward-amount))
    (discounted-premium (- initial-premium capped-reward))
  )
  (asserts! (> (len vehicle-id) u0) ERR-INVALID-AMOUNT)
  (asserts! (is-policy-active referrer-policy-id) ERR-POLICY-EXPIRED)
  (asserts! (not (is-eq (get holder referrer-data) tx-sender)) ERR-SELF-REFERRAL)
  (var-set policy-counter policy-id)
  (map-set policies
    { policy-id: policy-id }
    {
      holder: tx-sender,
      vehicle-id: vehicle-id,
      premium: discounted-premium,
      balance: u0,
      risk-score: u50,
      miles-driven: u0,
      harsh-events: u0,
      speed-violations: u0,
      created-at: stacks-block-height,
      expires-at: (+ stacks-block-height u52560),
      active: true
    })
  (map-set referral-links
    { referred-policy-id: policy-id }
    {
      referrer-policy-id: referrer-policy-id,
      reward-given: capped-reward,
      created-at: stacks-block-height
    })
  (match (map-get? referrals { referrer-policy-id: referrer-policy-id })
    existing-referrals
      (map-set referrals
        { referrer-policy-id: referrer-policy-id }
        {
          total-referrals: (+ (get total-referrals existing-referrals) u1),
          total-rewards: (+ (get total-rewards existing-referrals) capped-reward),
          active-referrals: (+ (get active-referrals existing-referrals) u1)
        })
      (map-set referrals
        { referrer-policy-id: referrer-policy-id }
        {
          total-referrals: u1,
          total-rewards: capped-reward,
          active-referrals: u1
        }))
  (map-set policies
    { policy-id: referrer-policy-id }
    (merge referrer-data { balance: (+ (get balance referrer-data) capped-reward) }))
  (ok policy-id)))

(define-public (claim-referral-bonus (policy-id uint))
  (let (
    (policy-data (unwrap! (get-policy-by-id policy-id) ERR-POLICY-NOT-FOUND))
    (referral-data (unwrap! (map-get? referrals { referrer-policy-id: policy-id }) ERR-INVALID-REFERRAL))
    (bonus-amount (/ (* (get total-referrals referral-data) u50) u1))
  )
  (asserts! (is-policy-holder policy-id tx-sender) ERR-NOT-AUTHORIZED)
  (asserts! (is-policy-active policy-id) ERR-POLICY-EXPIRED)
  (asserts! (>= (get total-referrals referral-data) u5) ERR-INVALID-REFERRAL)
  (map-set policies
    { policy-id: policy-id }
    (merge policy-data { balance: (+ (get balance policy-data) bonus-amount) }))
  (ok bonus-amount)))

(define-public (set-referral-reward (new-percent uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-percent u50) ERR-INVALID-AMOUNT)
    (var-set referral-reward-percent new-percent)
    (ok true)))

(define-public (deactivate-policy (policy-id uint))
  (let ((policy-data (unwrap! (get-policy-by-id policy-id) ERR-POLICY-NOT-FOUND)))
    (asserts! (is-policy-holder policy-id tx-sender) ERR-NOT-AUTHORIZED)
    (map-set policies
      { policy-id: policy-id }
      (merge policy-data { active: false }))
    (ok true)))

(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id }))

(define-read-only (get-telemetry (vehicle-id (string-ascii 20)) (timestamp uint))
  (map-get? telemetry-data { vehicle-id: vehicle-id, timestamp: timestamp }))

(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id }))

(define-read-only (get-device (device-id (string-ascii 30)))
  (map-get? iot-devices { device-id: device-id }))

(define-read-only (calculate-premium-quote (miles uint) (harsh-events uint) (violations uint))
  (let ((risk-score (calculate-risk-score miles harsh-events violations)))
    (calculate-dynamic-premium (var-get base-premium) risk-score)))

(define-read-only (get-contract-stats)
  {
    owner: (var-get contract-owner),
    total-policies: (var-get policy-counter),
    total-claims: (var-get claim-counter),
    base-premium: (var-get base-premium)
  })

(define-read-only (get-referral-stats (policy-id uint))
  (map-get? referrals { referrer-policy-id: policy-id }))

(define-read-only (get-referral-link (policy-id uint))
  (map-get? referral-links { referred-policy-id: policy-id }))

(define-read-only (calculate-referral-discount)
  (let (
    (base (var-get base-premium))
    (reward-percent (var-get referral-reward-percent))
    (discount (/ (* base reward-percent) u100))
  )
  (if (> discount (var-get max-referral-discount)) (var-get max-referral-discount) discount)))

