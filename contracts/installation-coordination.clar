
;; title: installation-coordination
;; version: 1.0.0
;; summary: Renewable energy installation coordination smart contract
;; description: Manages site registration, component verification, installer scheduling, and milestone tracking

;; constants
(define-constant contract-owner tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_SITE_NOT_FOUND (err u201))
(define-constant ERR_INSTALLER_NOT_FOUND (err u202))
(define-constant ERR_COMPONENT_NOT_FOUND (err u203))
(define-constant ERR_ALREADY_EXISTS (err u204))
(define-constant ERR_INVALID_MILESTONE (err u205))
(define-constant ERR_INSTALLATION_COMPLETE (err u206))
(define-constant ERR_INSUFFICIENT_COMPONENTS (err u207))
(define-constant ERR_INSTALLER_UNAVAILABLE (err u208))

;; installation status constants
(define-constant STATUS_SITE_REGISTERED u1)
(define-constant STATUS_COMPONENTS_VERIFIED u2)
(define-constant STATUS_INSTALLER_ASSIGNED u3)
(define-constant STATUS_INSTALLATION_STARTED u4)
(define-constant STATUS_MILESTONE_1_COMPLETE u5) ;; Foundation/mounting
(define-constant STATUS_MILESTONE_2_COMPLETE u6) ;; Component installation
(define-constant STATUS_MILESTONE_3_COMPLETE u7) ;; Electrical connections
(define-constant STATUS_INSTALLATION_COMPLETE u8)
(define-constant STATUS_QUALITY_APPROVED u9)

;; component type constants
(define-constant COMPONENT_SOLAR_PANEL u1)
(define-constant COMPONENT_WIND_TURBINE u2)
(define-constant COMPONENT_BATTERY_SYSTEM u3)
(define-constant COMPONENT_INVERTER u4)
(define-constant COMPONENT_MOUNTING_HARDWARE u5)

;; data vars
(define-data-var site-counter uint u0)
(define-data-var installer-counter uint u0)
(define-data-var component-delivery-counter uint u0)

;; data maps

;; Installation sites registry
(define-map installation-sites
  { site-id: uint }
  {
    site-owner: principal,
    site-name: (string-ascii 64),
    location-coordinates: (string-ascii 64),
    site-address: (string-ascii 128),
    capacity-mw: uint,
    terrain-type: (string-ascii 32),
    grid-connection-available: bool,
    environmental-permits: bool,
    status: uint,
    registered-at: uint,
    target-completion-date: uint,
    actual-completion-date: (optional uint),
    assigned-installer-id: (optional uint)
  }
)

;; Certified installer registry
(define-map installers
  { installer-id: uint }
  {
    address: principal,
    company-name: (string-ascii 64),
    certification-level: (string-ascii 32),
    specializations: (list 5 uint), ;; List of component types they can install
    license-number: (string-ascii 32),
    insurance-coverage: uint,
    reputation-score: uint,
    total-installations: uint,
    successful-installations: uint,
    is-available: bool,
    registered-at: uint
  }
)

;; Component delivery tracking for sites
(define-map component-deliveries
  { delivery-id: uint }
  {
    site-id: uint,
    component-type: uint,
    component-model: (string-ascii 64),
    quantity-delivered: uint,
    delivered-by: principal,
    delivery-timestamp: uint,
    condition-notes: (string-ascii 256),
    is-verified: bool,
    verified-by: (optional principal),
    verification-timestamp: (optional uint)
  }
)

;; Installation milestones tracking
(define-map installation-milestones
  { site-id: uint, milestone-id: uint }
  {
    milestone-name: (string-ascii 64),
    description: (string-ascii 256),
    completed-timestamp: (optional uint),
    completed-by: (optional principal),
    quality-check-passed: bool,
    inspector-notes: (optional (string-ascii 256)),
    photo-hash: (optional (buff 32)) ;; Hash of progress photos
  }
)

;; Site component requirements
(define-map site-requirements
  { site-id: uint, component-type: uint }
  {
    required-quantity: uint,
    delivered-quantity: uint,
    installed-quantity: uint,
    specifications: (string-ascii 128)
  }
)

;; Installation progress reports
(define-map progress-reports
  { site-id: uint, report-id: uint }
  {
    reporter: principal,
    report-timestamp: uint,
    progress-percentage: uint,
    current-phase: (string-ascii 64),
    issues-encountered: (optional (string-ascii 256)),
    next-steps: (string-ascii 256),
    estimated-completion: uint
  }
)

;; Site progress report counter
(define-map site-report-counter
  { site-id: uint }
  { counter: uint }
)

;; public functions

;; Register a new installation site
(define-public (register-site 
    (site-name (string-ascii 64))
    (location-coordinates (string-ascii 64))
    (site-address (string-ascii 128))
    (capacity-mw uint)
    (terrain-type (string-ascii 32))
    (grid-connection-available bool)
    (environmental-permits bool)
    (target-completion-date uint)
  )
  (let 
    (
      (new-site-id (+ (var-get site-counter) u1))
    )
    (asserts! (> capacity-mw u0) (err u209))
    (asserts! (> target-completion-date burn-block-height) (err u210))
    (map-set installation-sites 
      { site-id: new-site-id }
      {
        site-owner: tx-sender,
        site-name: site-name,
        location-coordinates: location-coordinates,
        site-address: site-address,
        capacity-mw: capacity-mw,
        terrain-type: terrain-type,
        grid-connection-available: grid-connection-available,
        environmental-permits: environmental-permits,
        status: STATUS_SITE_REGISTERED,
        registered-at: burn-block-height,
        target-completion-date: target-completion-date,
        actual-completion-date: none,
        assigned-installer-id: none
      }
    )
    (map-set site-report-counter
      { site-id: new-site-id }
      { counter: u0 }
    )
    (var-set site-counter new-site-id)
    (print { event: "site-registered", site-id: new-site-id, owner: tx-sender, capacity: capacity-mw })
    (ok new-site-id)
  )
)

;; Register certified installer
(define-public (register-installer 
    (company-name (string-ascii 64))
    (certification-level (string-ascii 32))
    (specializations (list 5 uint))
    (license-number (string-ascii 32))
    (insurance-coverage uint)
  )
  (let 
    (
      (new-installer-id (+ (var-get installer-counter) u1))
    )
    (asserts! (> insurance-coverage u0) (err u211))
    (map-set installers 
      { installer-id: new-installer-id }
      {
        address: tx-sender,
        company-name: company-name,
        certification-level: certification-level,
        specializations: specializations,
        license-number: license-number,
        insurance-coverage: insurance-coverage,
        reputation-score: u100, ;; Start with neutral reputation
        total-installations: u0,
        successful-installations: u0,
        is-available: true,
        registered-at: burn-block-height
      }
    )
    (var-set installer-counter new-installer-id)
    (print { event: "installer-registered", installer-id: new-installer-id, company: company-name })
    (ok new-installer-id)
  )
)

;; Log component delivery at site
(define-public (log-component-delivery 
    (site-id uint)
    (component-type uint)
    (component-model (string-ascii 64))
    (quantity-delivered uint)
    (condition-notes (string-ascii 256))
  )
  (let 
    (
      (site (map-get? installation-sites { site-id: site-id }))
      (new-delivery-id (+ (var-get component-delivery-counter) u1))
    )
    (asserts! (is-some site) ERR_SITE_NOT_FOUND)
    (asserts! (> quantity-delivered u0) (err u212))
    (map-set component-deliveries
      { delivery-id: new-delivery-id }
      {
        site-id: site-id,
        component-type: component-type,
        component-model: component-model,
        quantity-delivered: quantity-delivered,
        delivered-by: tx-sender,
        delivery-timestamp: burn-block-height,
        condition-notes: condition-notes,
        is-verified: false,
        verified-by: none,
        verification-timestamp: none
      }
    )
    (var-set component-delivery-counter new-delivery-id)
    (print { event: "component-delivered", site-id: site-id, delivery-id: new-delivery-id, component-type: component-type })
    (ok new-delivery-id)
  )
)

;; Assign installer to installation site
(define-public (assign-installer (site-id uint) (installer-id uint))
  (let 
    (
      (site (map-get? installation-sites { site-id: site-id }))
      (installer (map-get? installers { installer-id: installer-id }))
    )
    (asserts! (is-some site) ERR_SITE_NOT_FOUND)
    (asserts! (is-some installer) ERR_INSTALLER_NOT_FOUND)
    (asserts! (is-eq tx-sender (get site-owner (unwrap-panic site))) ERR_NOT_AUTHORIZED)
    (asserts! (get is-available (unwrap-panic installer)) ERR_INSTALLER_UNAVAILABLE)
    (asserts! (<= (get status (unwrap-panic site)) STATUS_COMPONENTS_VERIFIED) ERR_INSTALLATION_COMPLETE)
    (map-set installation-sites
      { site-id: site-id }
      (merge (unwrap-panic site) 
        { 
          assigned-installer-id: (some installer-id),
          status: STATUS_INSTALLER_ASSIGNED
        }
      )
    )
    (print { event: "installer-assigned", site-id: site-id, installer-id: installer-id })
    (ok true)
  )
)

;; Start installation process
(define-public (start-installation (site-id uint))
  (let 
    (
      (site (map-get? installation-sites { site-id: site-id }))
      (installer-id (get assigned-installer-id (unwrap! site ERR_SITE_NOT_FOUND)))
      (installer (map-get? installers { installer-id: (unwrap! installer-id ERR_INSTALLER_NOT_FOUND) }))
    )
    (asserts! (is-some site) ERR_SITE_NOT_FOUND)
    (asserts! (is-some installer-id) ERR_INSTALLER_NOT_FOUND)
    (asserts! (is-eq tx-sender (get address (unwrap-panic installer))) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status (unwrap-panic site)) STATUS_INSTALLER_ASSIGNED) ERR_INVALID_MILESTONE)
    (map-set installation-sites
      { site-id: site-id }
      (merge (unwrap-panic site) { status: STATUS_INSTALLATION_STARTED })
    )
    (print { event: "installation-started", site-id: site-id, installer: tx-sender })
    (ok true)
  )
)

;; Complete installation milestone with quality verification
(define-public (complete-milestone 
    (site-id uint) 
    (milestone-id uint)
    (milestone-name (string-ascii 64))
    (description (string-ascii 256))
    (quality-check-passed bool)
    (inspector-notes (optional (string-ascii 256)))
    (photo-hash (optional (buff 32)))
  )
  (let 
    (
      (site (map-get? installation-sites { site-id: site-id }))
      (installer-id (get assigned-installer-id (unwrap! site ERR_SITE_NOT_FOUND)))
      (installer (map-get? installers { installer-id: (unwrap! installer-id ERR_INSTALLER_NOT_FOUND) }))
    )
    (asserts! (is-some site) ERR_SITE_NOT_FOUND)
    (asserts! (or (is-eq tx-sender (get address (unwrap-panic installer)))
                  (is-eq tx-sender (get site-owner (unwrap-panic site)))) ERR_NOT_AUTHORIZED)
    (asserts! (>= (get status (unwrap-panic site)) STATUS_INSTALLATION_STARTED) ERR_INVALID_MILESTONE)
    (asserts! (< (get status (unwrap-panic site)) STATUS_INSTALLATION_COMPLETE) ERR_INSTALLATION_COMPLETE)
    (map-set installation-milestones
      { site-id: site-id, milestone-id: milestone-id }
      {
        milestone-name: milestone-name,
        description: description,
        completed-timestamp: (some burn-block-height),
        completed-by: (some tx-sender),
        quality-check-passed: quality-check-passed,
        inspector-notes: inspector-notes,
        photo-hash: photo-hash
      }
    )
    ;; Update site status based on milestone
    (let 
      (
        (new-status (calculate-site-status-from-milestone milestone-id))
      )
      (map-set installation-sites
        { site-id: site-id }
        (merge (unwrap-panic site) { status: new-status })
      )
      (print { event: "milestone-completed", site-id: site-id, milestone-id: milestone-id, quality-passed: quality-check-passed })
      (ok milestone-id)
    )
  )
)

;; Submit progress report
(define-public (submit-progress-report 
    (site-id uint)
    (progress-percentage uint)
    (current-phase (string-ascii 64))
    (issues-encountered (optional (string-ascii 256)))
    (next-steps (string-ascii 256))
    (estimated-completion uint)
  )
  (let 
    (
      (site (map-get? installation-sites { site-id: site-id }))
      (installer-id (get assigned-installer-id (unwrap! site ERR_SITE_NOT_FOUND)))
      (installer (map-get? installers { installer-id: (unwrap! installer-id ERR_INSTALLER_NOT_FOUND) }))
      (report-counter (default-to { counter: u0 } (map-get? site-report-counter { site-id: site-id })))
      (new-report-id (+ (get counter report-counter) u1))
    )
    (asserts! (is-some site) ERR_SITE_NOT_FOUND)
    (asserts! (is-eq tx-sender (get address (unwrap-panic installer))) ERR_NOT_AUTHORIZED)
    (asserts! (<= progress-percentage u100) (err u213))
    (asserts! (>= (get status (unwrap-panic site)) STATUS_INSTALLATION_STARTED) ERR_INVALID_MILESTONE)
    (map-set progress-reports
      { site-id: site-id, report-id: new-report-id }
      {
        reporter: tx-sender,
        report-timestamp: burn-block-height,
        progress-percentage: progress-percentage,
        current-phase: current-phase,
        issues-encountered: issues-encountered,
        next-steps: next-steps,
        estimated-completion: estimated-completion
      }
    )
    (map-set site-report-counter
      { site-id: site-id }
      { counter: new-report-id }
    )
    (print { event: "progress-reported", site-id: site-id, report-id: new-report-id, progress: progress-percentage })
    (ok new-report-id)
  )
)

;; Complete full installation and update installer reputation
(define-public (complete-installation (site-id uint))
  (let 
    (
      (site (map-get? installation-sites { site-id: site-id }))
      (installer-id (get assigned-installer-id (unwrap! site ERR_SITE_NOT_FOUND)))
      (installer (map-get? installers { installer-id: (unwrap! installer-id ERR_INSTALLER_NOT_FOUND) }))
    )
    (asserts! (is-some site) ERR_SITE_NOT_FOUND)
    (asserts! (or (is-eq tx-sender (get address (unwrap-panic installer)))
                  (is-eq tx-sender (get site-owner (unwrap-panic site)))) ERR_NOT_AUTHORIZED)
    (asserts! (>= (get status (unwrap-panic site)) STATUS_MILESTONE_3_COMPLETE) ERR_INVALID_MILESTONE)
    (map-set installation-sites
      { site-id: site-id }
      (merge (unwrap-panic site) 
        { 
          status: STATUS_INSTALLATION_COMPLETE,
          actual-completion-date: (some burn-block-height)
        }
      )
    )
    ;; Update installer reputation
    (begin 
      (try! (update-installer-reputation (unwrap-panic installer-id) true))
      (print { event: "installation-completed", site-id: site-id, completion-date: burn-block-height })
      (ok true)
    )
  )
)

;; read only functions

;; Get site information
(define-read-only (get-site-info (site-id uint))
  (map-get? installation-sites { site-id: site-id })
)

;; Get installer information
(define-read-only (get-installer-info (installer-id uint))
  (map-get? installers { installer-id: installer-id })
)

;; Get component delivery details
(define-read-only (get-delivery-details (delivery-id uint))
  (map-get? component-deliveries { delivery-id: delivery-id })
)

;; Get milestone information
(define-read-only (get-milestone-info (site-id uint) (milestone-id uint))
  (map-get? installation-milestones { site-id: site-id, milestone-id: milestone-id })
)

;; Get progress report
(define-read-only (get-progress-report (site-id uint) (report-id uint))
  (map-get? progress-reports { site-id: site-id, report-id: report-id })
)

;; Get site counter (total sites registered)
(define-read-only (get-site-counter)
  (var-get site-counter)
)

;; Get installer counter (total installers registered)
(define-read-only (get-installer-counter)
  (var-get installer-counter)
)

;; Check if installer can handle component type
(define-read-only (can-installer-handle-component (installer-id uint) (component-type uint))
  (let 
    (
      (installer (map-get? installers { installer-id: installer-id }))
    )
    (match installer
      installer-data (is-some (index-of (get specializations installer-data) component-type))
      false
    )
  )
)

;; private functions

;; Calculate site status from completed milestone
(define-private (calculate-site-status-from-milestone (milestone-id uint))
  (if (is-eq milestone-id u1)
    STATUS_MILESTONE_1_COMPLETE
    (if (is-eq milestone-id u2)
      STATUS_MILESTONE_2_COMPLETE
      (if (is-eq milestone-id u3)
        STATUS_MILESTONE_3_COMPLETE
        STATUS_INSTALLATION_STARTED ;; Default fallback
      )
    )
  )
)

;; Update installer reputation based on completion performance
(define-private (update-installer-reputation (installer-id uint) (successful bool))
  (let 
    (
      (installer (unwrap! (map-get? installers { installer-id: installer-id }) (err u214)))
      (new-total-installations (+ (get total-installations installer) u1))
      (new-successful-installations (if successful 
                                      (+ (get successful-installations installer) u1)
                                      (get successful-installations installer)))
      ;; Calculate reputation as percentage (0-200 scale)
      (new-reputation (if (> new-total-installations u0)
                        (/ (* new-successful-installations u200) new-total-installations)
                        u100))
    )
    (map-set installers
      { installer-id: installer-id }
      (merge installer {
        total-installations: new-total-installations,
        successful-installations: new-successful-installations,
        reputation-score: new-reputation
      })
    )
    (print { event: "installer-reputation-updated", installer-id: installer-id, new-reputation: new-reputation })
    (ok new-reputation)
  )
)

