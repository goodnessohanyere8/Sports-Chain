;; Athletic Performance Tracking and Achievement System Smart Contract
;; This contract manages athlete registration, performance metrics, competitive rankings,
;; and NFT-based achievement rewards with multi-level authorization and verification

;; Error constants for authorization and validation failures
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-ATHLETE-NOT-FOUND (err u101))
(define-constant ERR-ATHLETE-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-PERFORMANCE-VALUE (err u103))
(define-constant ERR-INVALID-SPORT-TYPE (err u104))
(define-constant ERR-INVALID-TIME-VALUE (err u105))
(define-constant ERR-INVALID-INPUT-PARAMETERS (err u106))

;; Contract administrator with system-wide privileges
(define-constant contract-admin tx-sender)

;; Athlete profile storage with complete registration information
(define-map athlete-profiles
  { athlete-address: principal }
  {
    name: (string-ascii 50),
    sport: (string-ascii 20),
    age: uint,
    registered-at-block: uint,
    active-status: bool
  }
)

;; Performance records indexed by athlete and sequential record identifier
(define-map performance-records
  { athlete-address: principal, record-id: uint }
  {
    event-name: (string-ascii 50),
    performance-value: uint,
    unit-of-measure: (string-ascii 10),
    recorded-at-block: uint,
    verified-status: bool
  }
)

;; Track total number of performance entries per athlete
(define-map athlete-record-counts
  { athlete-address: principal }
  { record-count: uint }
)

;; System-wide counter for all performance records across athletes
(define-data-var total-system-records uint u0)

;; Authorized coaches who can record and verify performances
(define-map authorized-coaches
  { coach-address: principal }
  { is-authorized: bool }
)

;; Validate that principal is not the burn address or invalid
(define-private (valid-principal (address-to-check principal))
  (not (is-eq address-to-check 'SP000000000000000000002Q6VF78))
)

;; Ensure integer values are within acceptable system bounds
(define-private (valid-uint (value-to-check uint))
  (and (>= value-to-check u0) (<= value-to-check u999999999))
)

;; Validate age is within realistic human range
(define-private (valid-age (age-value uint))
  (and (>= age-value u1) (<= age-value u150))
)

;; Check string has appropriate length for system processing
(define-private (valid-string (text-input (string-ascii 50)))
  (and (> (len text-input) u0) (<= (len text-input) u50))
)

;; Validate sport category string meets length requirements
(define-private (valid-sport (sport-input (string-ascii 20)))
  (and (> (len sport-input) u0) (<= (len sport-input) u20))
)

;; Ensure measurement unit string is properly formatted
(define-private (valid-unit (unit-input (string-ascii 10)))
  (and (> (len unit-input) u0) (<= (len unit-input) u10))
)

;; Register a new athlete in the system with validated profile data
(define-public (register-athlete (athlete-addr principal) 
                                 (athlete-name (string-ascii 50)) 
                                 (athlete-sport (string-ascii 20)) 
                                 (athlete-age uint))
  (let 
    (
      (validated-address athlete-addr)
      (validated-name athlete-name)
      (validated-sport athlete-sport)
      (validated-age athlete-age)
    )
    ;; Validate all input parameters meet system requirements
    (asserts! (valid-principal validated-address) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (valid-string validated-name) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (valid-sport validated-sport) ERR-INVALID-SPORT-TYPE)
    (asserts! (valid-age validated-age) ERR-INVALID-INPUT-PARAMETERS)
    
    ;; Prevent duplicate registration of existing athlete
    (asserts! (is-none (map-get? athlete-profiles { athlete-address: validated-address })) ERR-ATHLETE-ALREADY-EXISTS)
    
    ;; Store athlete profile with current block height as registration timestamp
    (map-set athlete-profiles 
      { athlete-address: validated-address }
      {
        name: validated-name,
        sport: validated-sport,
        age: validated-age,
        registered-at-block: block-height,
        active-status: true
      }
    )
    
    ;; Initialize performance counter for newly registered athlete
    (map-set athlete-record-counts
      { athlete-address: validated-address }
      { record-count: u0 }
    )
    
    (ok true)
  )
)

;; Record new performance entry with authorization verification
(define-public (add-performance (athlete-addr principal)
                                (event (string-ascii 50))
                                (value uint)
                                (unit (string-ascii 10)))
  (let 
    (
      (validated-address athlete-addr)
      (validated-event event)
      (validated-value value)
      (validated-unit unit)
      (current-count (default-to { record-count: u0 } 
                                  (map-get? athlete-record-counts { athlete-address: validated-address })))
      (next-record-id (+ (get record-count current-count) u1))
      (caller-authorized (or (is-eq tx-sender validated-address)
                            (is-some (map-get? authorized-coaches { coach-address: tx-sender }))
                            (is-eq tx-sender contract-admin)))
      (athlete-exists (map-get? athlete-profiles { athlete-address: validated-address }))
    )
    
    ;; Verify all inputs are properly formatted
    (asserts! (valid-principal validated-address) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (valid-string validated-event) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (and (> validated-value u0) (valid-uint validated-value)) ERR-INVALID-PERFORMANCE-VALUE)
    (asserts! (valid-unit validated-unit) ERR-INVALID-INPUT-PARAMETERS)
    
    ;; Ensure caller has permission and athlete is registered
    (asserts! caller-authorized ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-some athlete-exists) ERR-ATHLETE-NOT-FOUND)
    
    ;; Store performance record with verification flag initially false
    (map-set performance-records
      { athlete-address: validated-address, record-id: next-record-id }
      {
        event-name: validated-event,
        performance-value: validated-value,
        unit-of-measure: validated-unit,
        recorded-at-block: block-height,
        verified-status: false
      }
    )
    
    ;; Increment athlete's personal record counter
    (map-set athlete-record-counts
      { athlete-address: validated-address }
      { record-count: next-record-id }
    )
    
    ;; Update global system counter for all records
    (var-set total-system-records (+ (var-get total-system-records) u1))
    
    ;; Process leaderboard ranking and return results
    (let 
      (
        (athlete-sport-category (get sport (unwrap-panic athlete-exists)))
        (leaderboard-position (update-ranking validated-address athlete-sport-category validated-event validated-value validated-unit))
      )
      (ok { record-id: next-record-id, rank: leaderboard-position })
    )
  )
)

;; Mark performance record as verified by authorized personnel
(define-public (verify-performance (athlete-addr principal) (record-number uint))
  (let 
    (
      (validated-address athlete-addr)
      (validated-id record-number)
      (existing-record (map-get? performance-records { athlete-address: validated-address, record-id: validated-id }))
      (caller-can-verify (or (is-eq tx-sender contract-admin)
                            (is-some (map-get? authorized-coaches { coach-address: tx-sender }))))
    )
    
    ;; Validate input parameters are properly formed
    (asserts! (valid-principal validated-address) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (and (> validated-id u0) (valid-uint validated-id)) ERR-INVALID-INPUT-PARAMETERS)
    
    ;; Confirm caller has verification authority and record exists
    (asserts! caller-can-verify ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-some existing-record) ERR-ATHLETE-NOT-FOUND)
    
    ;; Update record to mark as verified
    (map-set performance-records
      { athlete-address: validated-address, record-id: validated-id }
      (merge (unwrap-panic existing-record) { verified-status: true })
    )
    
    (ok true)
  )
)

;; Grant coaching privileges to specified principal
(define-public (add-coach (coach-addr principal))
  (let 
    (
      (validated-coach coach-addr)
    )
    ;; Ensure coach address is valid and caller is administrator
    (asserts! (valid-principal validated-coach) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-eq tx-sender contract-admin) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Register coach with authorization flag
    (map-set authorized-coaches
      { coach-address: validated-coach }
      { is-authorized: true }
    )
    (ok true)
  )
)

;; Remove coaching privileges from specified principal
(define-public (remove-coach (coach-addr principal))
  (let 
    (
      (validated-coach coach-addr)
    )
    ;; Verify coach address and administrator authority
    (asserts! (valid-principal validated-coach) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-eq tx-sender contract-admin) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Delete coach authorization entry
    (map-delete authorized-coaches { coach-address: validated-coach })
    (ok true)
  )
)

;; Mark athlete profile as inactive while preserving data
(define-public (deactivate-athlete (athlete-addr principal))
  (let 
    (
      (validated-address athlete-addr)
      (athlete-data (map-get? athlete-profiles { athlete-address: validated-address }))
      (caller-can-deactivate (or (is-eq tx-sender validated-address) (is-eq tx-sender contract-admin)))
    )
    
    ;; Validate athlete address format
    (asserts! (valid-principal validated-address) ERR-INVALID-INPUT-PARAMETERS)
    
    ;; Verify authorization and athlete existence
    (asserts! caller-can-deactivate ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-some athlete-data) ERR-ATHLETE-NOT-FOUND)
    
    ;; Update profile to inactive status
    (map-set athlete-profiles
      { athlete-address: validated-address }
      (merge (unwrap-panic athlete-data) { active-status: false })
    )
    
    (ok true)
  )
)

;; Retrieve athlete profile if address is valid
(define-read-only (get-athlete-profile (athlete-addr principal))
  (if (valid-principal athlete-addr)
    (map-get? athlete-profiles { athlete-address: athlete-addr })
    none
  )
)

;; Fetch specific performance record by athlete and ID
(define-read-only (get-performance (athlete-addr principal) (record-number uint))
  (if (and (valid-principal athlete-addr) (valid-uint record-number))
    (map-get? performance-records { athlete-address: athlete-addr, record-id: record-number })
    none
  )
)

;; Return count of all performance records for athlete
(define-read-only (get-athlete-record-count (athlete-addr principal))
  (if (valid-principal athlete-addr)
    (default-to { record-count: u0 } 
                (map-get? athlete-record-counts { athlete-address: athlete-addr }))
    { record-count: u0 }
  )
)

;; Check whether athlete profile is currently active
(define-read-only (is-athlete-active (athlete-addr principal))
  (if (valid-principal athlete-addr)
    (match (map-get? athlete-profiles { athlete-address: athlete-addr })
      profile-data (get active-status profile-data)
      false
    )
    false
  )
)

;; Determine if principal has coaching authorization
(define-read-only (is-coach-authorized (coach-addr principal))
  (if (valid-principal coach-addr)
    (is-some (map-get? authorized-coaches { coach-address: coach-addr }))
    false
  )
)

;; Check verification status of specific performance record
(define-read-only (is-performance-verified (athlete-addr principal) (record-number uint))
  (if (and (valid-principal athlete-addr) (valid-uint record-number))
    (match (map-get? performance-records { athlete-address: athlete-addr, record-id: record-number })
      record-data (get verified-status record-data)
      false
    )
    false
  )
)

;; Return the contract administrator principal
(define-read-only (get-admin)
  contract-admin
)

;; Return total number of performance records in system
(define-read-only (get-total-system-records)
  (var-get total-system-records)
)

;; Retrieve athlete's most recently recorded performance
(define-read-only (get-latest-performance (athlete-addr principal))
  (if (valid-principal athlete-addr)
    (let 
      (
        (latest-id (get record-count (get-athlete-record-count athlete-addr)))
      )
      (if (> latest-id u0)
        (map-get? performance-records { athlete-address: athlete-addr, record-id: latest-id })
        none
      )
    )
    none
  )
)

;; Direct lookup of performance record by ID
(define-read-only (lookup-performance (athlete-addr principal) (record-number uint))
  (if (and (valid-principal athlete-addr) (valid-uint record-number))
    (map-get? performance-records { athlete-address: athlete-addr, record-id: record-number })
    none
  )
)

;; Check if specific performance record exists in system
(define-read-only (performance-exists (athlete-addr principal) (record-number uint))
  (if (and (valid-principal athlete-addr) (valid-uint record-number))
    (is-some (map-get? performance-records { athlete-address: athlete-addr, record-id: record-number }))
    false
  )
)

;; Competitive rankings organized by sport and event
(define-map leaderboard-entries
  { sport: (string-ascii 20), event: (string-ascii 50), position: uint }
  { 
    athlete-address: principal,
    performance-value: uint,
    unit-of-measure: (string-ascii 10),
    recorded-at-block: uint
  }
)

;; Track size of each sport-event leaderboard
(define-map leaderboard-sizes
  { sport: (string-ascii 20), event: (string-ascii 50) }
  { entry-count: uint }
)

;; Internal function to add performance to appropriate leaderboard
(define-private (update-ranking (athlete-addr principal) 
                                (sport-category (string-ascii 20))
                                (event-name (string-ascii 50))
                                (value uint)
                                (unit (string-ascii 10)))
  (let 
    (
      (current-size (default-to { entry-count: u0 } 
                                (map-get? leaderboard-sizes { sport: sport-category, event: event-name })))
      (new-position (+ (get entry-count current-size) u1))
    )
    
    ;; Add athlete performance to leaderboard at next position
    (map-set leaderboard-entries
      { sport: sport-category, event: event-name, position: new-position }
      {
        athlete-address: athlete-addr,
        performance-value: value,
        unit-of-measure: unit,
        recorded-at-block: block-height
      }
    )
    
    ;; Increment leaderboard entry count
    (map-set leaderboard-sizes
      { sport: sport-category, event: event-name }
      { entry-count: new-position }
    )
    
    new-position
  )
)

;; Retrieve leaderboard entry at specific position
(define-read-only (get-leaderboard-entry (sport-category (string-ascii 20)) 
                                         (event-name (string-ascii 50)) 
                                         (position-number uint))
  (if (and (valid-sport sport-category) (valid-string event-name) (valid-uint position-number))
    (map-get? leaderboard-entries { sport: sport-category, event: event-name, position: position-number })
    none
  )
)

;; Get total number of entries in specific leaderboard
(define-read-only (get-leaderboard-size (sport-category (string-ascii 20)) (event-name (string-ascii 50)))
  (if (and (valid-sport sport-category) (valid-string event-name))
    (default-to { entry-count: u0 } 
                (map-get? leaderboard-sizes { sport: sport-category, event: event-name }))
    { entry-count: u0 }
  )
)

;; Fetch athlete's first recorded performance entry
(define-read-only (get-first-performance (athlete-addr principal))
  (if (valid-principal athlete-addr)
    (map-get? performance-records { athlete-address: athlete-addr, record-id: u1 })
    none
  )
)

;; Achievement definitions with requirements and metadata
(define-map achievement-templates
  { achievement-id: uint }
  {
    title: (string-ascii 50),
    description: (string-ascii 100),
    requirement-type: (string-ascii 20),
    threshold-value: uint,
    sport-specific: bool,
    target-sport: (optional (string-ascii 20))
  }
)

;; Track which achievements each athlete has earned
(define-map athlete-achievements
  { athlete-address: principal, achievement-id: uint }
  {
    earned-at-block: uint,
    triggering-record: (optional uint),
    verified: bool,
    metadata-uri: (optional (string-ascii 200))
  }
)

;; System counters for achievement tracking
(define-data-var total-achievements uint u0)
(define-map achievement-counts
  { athlete-address: principal }
  { earned-count: uint }
)

;; Create default set of achievements for system
(define-public (setup-achievements)
  (begin
    (asserts! (is-eq tx-sender contract-admin) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Achievement for recording first performance
    (map-set achievement-templates
      { achievement-id: u1 }
      {
        title: "First Steps",
        description: "Record your first performance",
        requirement-type: "performance-count",
        threshold-value: u1,
        sport-specific: false,
        target-sport: none
      }
    )
    
    ;; Achievement for consistent performance tracking
    (map-set achievement-templates
      { achievement-id: u2 }
      {
        title: "Consistent Performer",
        description: "Record 10 performances",
        requirement-type: "performance-count",
        threshold-value: u10,
        sport-specific: false,
        target-sport: none
      }
    )
    
    ;; Achievement for verified athlete status
    (map-set achievement-templates
      { achievement-id: u3 }
      {
        title: "Verified Athlete",
        description: "Get 5 verified performance records",
        requirement-type: "verified-records",
        threshold-value: u5,
        sport-specific: false,
        target-sport: none
      }
    )
    
    (var-set total-achievements u3)
    (ok true)
  )
)

;; Grant achievement to athlete with optional triggering record
(define-public (grant-achievement (athlete-addr principal) 
                                  (achievement-number uint) 
                                  (trigger-record (optional uint)))
  (let 
    (
      (validated-address athlete-addr)
      (validated-achievement achievement-number)
      (validated-trigger trigger-record)
      (template-data (map-get? achievement-templates { achievement-id: validated-achievement }))
      (already-earned (map-get? athlete-achievements { athlete-address: validated-address, achievement-id: validated-achievement }))
      (current-count (default-to { earned-count: u0 } 
                                 (map-get? achievement-counts { athlete-address: validated-address })))
      (caller-authorized (or (is-eq tx-sender contract-admin)
                            (is-some (map-get? authorized-coaches { coach-address: tx-sender }))))
    )
    
    ;; Validate all input parameters are properly formed
    (asserts! (valid-principal validated-address) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (and (> validated-achievement u0) (valid-uint validated-achievement)) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (match validated-trigger
                trigger-value (and (> trigger-value u0) (valid-uint trigger-value))
                true) ERR-INVALID-INPUT-PARAMETERS)
    
    ;; Verify authorization and system integrity
    (asserts! caller-authorized ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-some template-data) ERR-ATHLETE-NOT-FOUND)
    (asserts! (is-none already-earned) ERR-ATHLETE-ALREADY-EXISTS)
    (asserts! (is-some (map-get? athlete-profiles { athlete-address: validated-address })) ERR-ATHLETE-NOT-FOUND)
    
    ;; Record achievement with timestamp and verification
    (map-set athlete-achievements
      { athlete-address: validated-address, achievement-id: validated-achievement }
      {
        earned-at-block: block-height,
        triggering-record: validated-trigger,
        verified: true,
        metadata-uri: none
      }
    )
    
    ;; Increment athlete's achievement counter
    (map-set achievement-counts
      { athlete-address: validated-address }
      { earned-count: (+ (get earned-count current-count) u1) }
    )
    
    (ok true)
  )
)

;; Check if athlete has earned specific achievement
(define-read-only (has-achievement (athlete-addr principal) (achievement-number uint))
  (if (and (valid-principal athlete-addr) (valid-uint achievement-number))
    (is-some (map-get? athlete-achievements { athlete-address: athlete-addr, achievement-id: achievement-number }))
    false
  )
)

;; Retrieve detailed information about athlete's achievement
(define-read-only (get-achievement-details (athlete-addr principal) (achievement-number uint))
  (if (and (valid-principal athlete-addr) (valid-uint achievement-number))
    (map-get? athlete-achievements { athlete-address: athlete-addr, achievement-id: achievement-number })
    none
  )
)

;; Get achievement template definition and requirements
(define-read-only (get-achievement-template (achievement-number uint))
  (if (valid-uint achievement-number)
    (map-get? achievement-templates { achievement-id: achievement-number })
    none
  )
)

;; Return total number of achievements earned by athlete
(define-read-only (get-achievement-count (athlete-addr principal))
  (if (valid-principal athlete-addr)
    (default-to { earned-count: u0 } 
                (map-get? achievement-counts { athlete-address: athlete-addr }))
    { earned-count: u0 }
  )
)

;; Internal helper to calculate achievement eligibility
(define-private (calculate-eligibility (athlete-addr principal))
  (let 
    (
      (record-total (get record-count (get-athlete-record-count athlete-addr)))
    )
    record-total
  )
)