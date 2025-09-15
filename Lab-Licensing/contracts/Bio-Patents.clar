;; Automated Synthetic Biology Licensing Smart Contract
;; Manages licensing, royalties, and compliance for synthetic biology innovations

;; Error Constants
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INVALID-LICENSE-ID (err u101))
(define-constant ERR-LICENSE-NOT-FOUND (err u102))
(define-constant ERR-LICENSE-EXPIRED (err u103))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u104))
(define-constant ERR-INVALID-PERCENTAGE (err u105))
(define-constant ERR-ALREADY-EXISTS (err u106))
(define-constant ERR-INVALID-DURATION (err u107))
(define-constant ERR-TRANSFER-FAILED (err u108))
(define-constant ERR-INVALID-PRINCIPAL (err u109))
(define-constant ERR-LICENSE-SUSPENDED (err u110))
(define-constant ERR-INVALID-CATEGORY (err u111))
(define-constant ERR-COMPLIANCE-VIOLATION (err u112))
(define-constant ERR-LIST-FULL (err u113))
(define-constant ERR-INVALID-INPUT (err u114))

;; Validation Constants
(define-constant MIN-ROYALTY-RATE u0)
(define-constant MAX-ROYALTY-RATE u10000) ;; 100% in basis points
(define-constant MIN-LICENSE-DURATION u1)
(define-constant MAX-LICENSE-DURATION u31536000) ;; 1 year in seconds
(define-constant MIN-LICENSE-FEE u1000000) ;; 1 STX in microSTX

;; Contract Constants
(define-constant contract-owner tx-sender)
(define-constant license-registry-name "synthetic-biology-licenses")

;; Data Variables
(define-data-var next-license-id uint u1)
(define-data-var platform-fee-rate uint u250) ;; 2.5% in basis points
(define-data-var compliance-officer principal contract-owner)

;; License Categories
(define-constant CATEGORY-RESEARCH u1)
(define-constant CATEGORY-COMMERCIAL u2)
(define-constant CATEGORY-EDUCATIONAL u3)
(define-constant CATEGORY-NON-PROFIT u4)

;; License Status
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-EXPIRED u2)
(define-constant STATUS-SUSPENDED u3)
(define-constant STATUS-REVOKED u4)

;; Data Maps
(define-map licenses
  { license-id: uint }
  {
    licensor: principal,
    licensee: principal,
    innovation-hash: (string-ascii 64),
    category: uint,
    royalty-rate: uint,
    license-fee: uint,
    created-at: uint,
    expires-at: uint,
    status: uint,
    revenue-generated: uint,
    compliance-score: uint
  }
)

(define-map license-metadata
  { license-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    technical-specs: (string-ascii 1000),
    regulatory-info: (string-ascii 500)
  }
)

(define-map innovation-licenses
  { innovation-hash: (string-ascii 64) }
  { license-ids: (list 100 uint) }
)

(define-map user-licenses
  { user: principal }
  { owned-licenses: (list 100 uint), licensed-innovations: (list 100 uint) }
)

(define-map royalty-payments
  { license-id: uint, payment-id: uint }
  {
    payer: principal,
    amount: uint,
    timestamp: uint,
    revenue-reported: uint
  }
)

(define-map compliance-records
  { license-id: uint, record-id: uint }
  {
    compliance-officer: principal,
    score: uint,
    notes: (string-ascii 500),
    timestamp: uint
  }
)

;; Private Functions

(define-private (is-contract-owner (user principal))
  (is-eq user contract-owner)
)

(define-private (is-compliance-officer (user principal))
  (is-eq user (var-get compliance-officer))
)

(define-private (is-valid-category (category uint))
  (and (>= category CATEGORY-RESEARCH) (<= category CATEGORY-NON-PROFIT))
)

(define-private (is-valid-royalty-rate (rate uint))
  (and (>= rate MIN-ROYALTY-RATE) (<= rate MAX-ROYALTY-RATE))
)

(define-private (is-valid-duration (duration uint))
  (and (>= duration MIN-LICENSE-DURATION) (<= duration MAX-LICENSE-DURATION))
)

(define-private (is-valid-fee (fee uint))
  (>= fee MIN-LICENSE-FEE)
)

(define-private (is-valid-string-ascii-64 (input (string-ascii 64)))
  (> (len input) u0)
)

(define-private (is-valid-string-ascii-100 (input (string-ascii 100)))
  (> (len input) u0)
)

(define-private (is-valid-string-ascii-500 (input (string-ascii 500)))
  (> (len input) u0)
)

(define-private (is-valid-string-ascii-1000 (input (string-ascii 1000)))
  (> (len input) u0)
)

(define-private (is-valid-license-id (license-id uint))
  (and (> license-id u0) (< license-id (var-get next-license-id)))
)

(define-private (is-valid-compliance-score (score uint))
  (<= score u100)
)

(define-private (is-valid-principal (user principal))
  (not (is-eq user 'SP000000000000000000002Q6VF78))
)

(define-private (get-current-time)
  stacks-block-height ;; Using stacks-block-height as proxy for timestamp
)

(define-private (is-license-active (license-data (optional {licensor: principal, licensee: principal, innovation-hash: (string-ascii 64), category: uint, royalty-rate: uint, license-fee: uint, created-at: uint, expires-at: uint, status: uint, revenue-generated: uint, compliance-score: uint})))
  (match license-data
    license (and 
              (is-eq (get status license) STATUS-ACTIVE)
              (> (get expires-at license) (get-current-time)))
    false
  )
)

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-rate)) u10000)
)

(define-private (calculate-royalty-payment (revenue uint) (royalty-rate uint))
  (/ (* revenue royalty-rate) u10000)
)

(define-private (add-license-to-innovation (innovation-hash (string-ascii 64)) (license-id uint))
  (let ((current-licenses (default-to { license-ids: (list) } 
                                     (map-get? innovation-licenses { innovation-hash: innovation-hash }))))
    (match (as-max-len? (append (get license-ids current-licenses) license-id) u100)
      updated-list (begin
                     (map-set innovation-licenses 
                              { innovation-hash: innovation-hash }
                              { license-ids: updated-list })
                     (ok true))
      ERR-LIST-FULL
    )
  )
)

(define-private (add-license-to-user (user principal) (license-id uint) (is-owner bool))
  (let ((current-data (default-to { owned-licenses: (list), licensed-innovations: (list) }
                                 (map-get? user-licenses { user: user }))))
    (if is-owner
      (match (as-max-len? (append (get owned-licenses current-data) license-id) u100)
        updated-owned (begin
                        (map-set user-licenses 
                                 { user: user }
                                 (merge current-data { owned-licenses: updated-owned }))
                        (ok true))
        ERR-LIST-FULL)
      (match (as-max-len? (append (get licensed-innovations current-data) license-id) u100)
        updated-licensed (begin
                           (map-set user-licenses 
                                    { user: user }
                                    (merge current-data { licensed-innovations: updated-licensed }))
                           (ok true))
        ERR-LIST-FULL)
    )
  )
)

;; Read-only Functions

(define-read-only (get-license (license-id uint))
  (map-get? licenses { license-id: license-id })
)

(define-read-only (get-license-metadata (license-id uint))
  (map-get? license-metadata { license-id: license-id })
)

(define-read-only (get-innovation-licenses (innovation-hash (string-ascii 64)))
  (map-get? innovation-licenses { innovation-hash: innovation-hash })
)

(define-read-only (get-user-licenses (user principal))
  (map-get? user-licenses { user: user })
)

(define-read-only (get-platform-fee-rate)
  (var-get platform-fee-rate)
)

(define-read-only (get-next-license-id)
  (var-get next-license-id)
)

(define-read-only (is-license-valid (license-id uint))
  (let ((license-data (get-license license-id)))
    (is-license-active license-data)
  )
)

(define-read-only (calculate-license-value (license-id uint))
  (match (get-license license-id)
    license-data (ok {
      base-fee: (get license-fee license-data),
      total-revenue: (get revenue-generated license-data),
      estimated-royalties: (calculate-royalty-payment 
                           (get revenue-generated license-data) 
                           (get royalty-rate license-data))
    })
    ERR-LICENSE-NOT-FOUND
  )
)

;; Public Functions

(define-public (create-license 
                (licensee principal)
                (innovation-hash (string-ascii 64))
                (category uint)
                (royalty-rate uint)
                (license-fee uint)
                (duration uint)
                (title (string-ascii 100))
                (description (string-ascii 500))
                (technical-specs (string-ascii 1000))
                (regulatory-info (string-ascii 500)))
  (let ((license-id (var-get next-license-id))
        (current-time (get-current-time))
        (expires-at (+ current-time duration)))
    
    ;; Input validation
    (asserts! (is-valid-string-ascii-64 innovation-hash) ERR-INVALID-INPUT)
    (asserts! (is-valid-string-ascii-100 title) ERR-INVALID-INPUT)
    (asserts! (is-valid-string-ascii-500 description) ERR-INVALID-INPUT)
    (asserts! (is-valid-string-ascii-1000 technical-specs) ERR-INVALID-INPUT)
    (asserts! (is-valid-string-ascii-500 regulatory-info) ERR-INVALID-INPUT)
    
    ;; Business logic validation
    (asserts! (is-valid-category category) ERR-INVALID-CATEGORY)
    (asserts! (is-valid-royalty-rate royalty-rate) ERR-INVALID-PERCENTAGE)
    (asserts! (is-valid-fee license-fee) ERR-INSUFFICIENT-PAYMENT)
    (asserts! (is-valid-duration duration) ERR-INVALID-DURATION)
    (asserts! (not (is-eq tx-sender licensee)) ERR-INVALID-PRINCIPAL)
    
    ;; Process payment
    (try! (stx-transfer? license-fee tx-sender (as-contract tx-sender)))
    
    ;; Create license record with validated data
    (map-set licenses
             { license-id: license-id }
             {
               licensor: tx-sender,
               licensee: licensee,
               innovation-hash: innovation-hash,
               category: category,
               royalty-rate: royalty-rate,
               license-fee: license-fee,
               created-at: current-time,
               expires-at: expires-at,
               status: STATUS-ACTIVE,
               revenue-generated: u0,
               compliance-score: u100
             })
    
    ;; Set metadata with validated data
    (map-set license-metadata
             { license-id: license-id }
             {
               title: title,
               description: description,
               technical-specs: technical-specs,
               regulatory-info: regulatory-info
             })
    
    ;; Update indexes
    (try! (add-license-to-innovation innovation-hash license-id))
    (try! (add-license-to-user tx-sender license-id true))
    (try! (add-license-to-user licensee license-id false))
    
    ;; Increment license ID counter
    (var-set next-license-id (+ license-id u1))
    
    (ok license-id)
  )
)

(define-public (pay-royalty (license-id uint) (revenue-amount uint))
  (let ((license-data (unwrap! (get-license license-id) ERR-LICENSE-NOT-FOUND))
        (royalty-amount (calculate-royalty-payment revenue-amount (get royalty-rate license-data)))
        (platform-fee (calculate-platform-fee royalty-amount))
        (licensor-payment (- royalty-amount platform-fee)))
    
    ;; Input validation
    (asserts! (is-valid-license-id license-id) ERR-INVALID-LICENSE-ID)
    
    ;; Validate license is active
    (asserts! (is-license-active (some license-data)) ERR-LICENSE-EXPIRED)
    (asserts! (is-eq tx-sender (get licensee license-data)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (> royalty-amount u0) ERR-INSUFFICIENT-PAYMENT)
    
    ;; Process payments
    (try! (stx-transfer? licensor-payment tx-sender (get licensor license-data)))
    (try! (stx-transfer? platform-fee tx-sender contract-owner))
    
    ;; Update license revenue
    (map-set licenses
             { license-id: license-id }
             (merge license-data 
                   { revenue-generated: (+ (get revenue-generated license-data) revenue-amount) }))
    
    (ok { royalty-paid: royalty-amount, platform-fee: platform-fee })
  )
)

(define-public (suspend-license (license-id uint))
  (let ((license-data (unwrap! (get-license license-id) ERR-LICENSE-NOT-FOUND)))
    ;; Input validation
    (asserts! (is-valid-license-id license-id) ERR-INVALID-LICENSE-ID)
    
    (asserts! (or (is-contract-owner tx-sender) 
                  (is-compliance-officer tx-sender)
                  (is-eq tx-sender (get licensor license-data))) ERR-UNAUTHORIZED-ACCESS)
    
    (map-set licenses
             { license-id: license-id }
             (merge license-data { status: STATUS-SUSPENDED }))
    
    (ok true)
  )
)

(define-public (reactivate-license (license-id uint))
  (let ((license-data (unwrap! (get-license license-id) ERR-LICENSE-NOT-FOUND)))
    ;; Input validation
    (asserts! (is-valid-license-id license-id) ERR-INVALID-LICENSE-ID)
    
    (asserts! (is-eq (get status license-data) STATUS-SUSPENDED) ERR-INVALID-LICENSE-ID)
    (asserts! (or (is-contract-owner tx-sender) 
                  (is-compliance-officer tx-sender)
                  (is-eq tx-sender (get licensor license-data))) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (> (get expires-at license-data) (get-current-time)) ERR-LICENSE-EXPIRED)
    
    (map-set licenses
             { license-id: license-id }
             (merge license-data { status: STATUS-ACTIVE }))
    
    (ok true)
  )
)

(define-public (update-compliance-score (license-id uint) (new-score uint) (notes (string-ascii 500)))
  (let ((license-data (unwrap! (get-license license-id) ERR-LICENSE-NOT-FOUND)))
    ;; Input validation
    (asserts! (is-valid-license-id license-id) ERR-INVALID-LICENSE-ID)
    (asserts! (is-valid-compliance-score new-score) ERR-INVALID-PERCENTAGE)
    (asserts! (is-valid-string-ascii-500 notes) ERR-INVALID-INPUT)
    
    (asserts! (is-compliance-officer tx-sender) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Update license compliance score
    (map-set licenses
             { license-id: license-id }
             (merge license-data { compliance-score: new-score }))
    
    ;; Suspend license if compliance is too low
    (if (< new-score u50)
      (map-set licenses
               { license-id: license-id }
               (merge license-data { status: STATUS-SUSPENDED, compliance-score: new-score }))
      true
    )
    
    (ok true)
  )
)

(define-public (transfer-license (license-id uint) (new-licensee principal))
  (let ((license-data (unwrap! (get-license license-id) ERR-LICENSE-NOT-FOUND)))
    ;; Input validation
    (asserts! (is-valid-license-id license-id) ERR-INVALID-LICENSE-ID)
    
    (asserts! (is-eq tx-sender (get licensee license-data)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-license-active (some license-data)) ERR-LICENSE-EXPIRED)
    (asserts! (not (is-eq new-licensee (get licensee license-data))) ERR-INVALID-PRINCIPAL)
    
    ;; Update license record
    (map-set licenses
             { license-id: license-id }
             (merge license-data { licensee: new-licensee }))
    
    ;; Update user indexes
    (try! (add-license-to-user new-licensee license-id false))
    
    (ok true)
  )
)

(define-public (extend-license (license-id uint) (additional-duration uint))
  (let ((license-data (unwrap! (get-license license-id) ERR-LICENSE-NOT-FOUND))
        (extension-fee (/ (get license-fee license-data) u2))) ;; 50% of original fee
    
    ;; Input validation
    (asserts! (is-valid-license-id license-id) ERR-INVALID-LICENSE-ID)
    (asserts! (is-valid-duration additional-duration) ERR-INVALID-DURATION)
    
    (asserts! (is-eq tx-sender (get licensee license-data)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-license-active (some license-data)) ERR-LICENSE-EXPIRED)
    
    ;; Process extension fee
    (try! (stx-transfer? extension-fee tx-sender (get licensor license-data)))
    
    ;; Update expiration
    (map-set licenses
             { license-id: license-id }
             (merge license-data 
                   { expires-at: (+ (get expires-at license-data) additional-duration) }))
    
    (ok true)
  )
)

;; Administrative Functions

(define-public (set-platform-fee-rate (new-rate uint))
  (begin
    (asserts! (is-contract-owner tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-royalty-rate new-rate) ERR-INVALID-PERCENTAGE)
    (var-set platform-fee-rate new-rate)
    (ok true)
  )
)

(define-public (set-compliance-officer (new-officer principal))
  (begin
    (asserts! (is-contract-owner tx-sender) ERR-UNAUTHORIZED-ACCESS)
    ;; Validate the new officer principal is valid
    (asserts! (is-valid-principal new-officer) ERR-INVALID-PRINCIPAL)
    (var-set compliance-officer new-officer)
    (ok true)
  )
)

(define-public (emergency-pause-license (license-id uint))
  (let ((license-data (unwrap! (get-license license-id) ERR-LICENSE-NOT-FOUND)))
    ;; Input validation
    (asserts! (is-valid-license-id license-id) ERR-INVALID-LICENSE-ID)
    
    (asserts! (is-contract-owner tx-sender) ERR-UNAUTHORIZED-ACCESS)
    
    (map-set licenses
             { license-id: license-id }
             (merge license-data { status: STATUS-REVOKED }))
    
    (ok true)
  )
)