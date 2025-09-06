
;; title: component-transport
;; version: 1.0.0
;; summary: Renewable energy component transportation management smart contract
;; description: Manages end-to-end tracking of renewable energy components from manufacturing to delivery sites

;; constants
(define-constant contract-owner tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_SHIPMENT_NOT_FOUND (err u101))
(define-constant ERR_CARRIER_NOT_FOUND (err u102))
(define-constant ERR_INVALID_STATUS_TRANSITION (err u103))
(define-constant ERR_ALREADY_EXISTS (err u104))
(define-constant ERR_INVALID_COORDINATES (err u105))
(define-constant ERR_SHIPMENT_ALREADY_DELIVERED (err u106))
(define-constant ERR_INVALID_CARRIER (err u107))

;; shipment status constants
(define-constant STATUS_CREATED u1)
(define-constant STATUS_PICKED_UP u2)
(define-constant STATUS_IN_TRANSIT u3)
(define-constant STATUS_OUT_FOR_DELIVERY u4)
(define-constant STATUS_DELIVERED u5)
(define-constant STATUS_DISPUTED u6)

;; data vars
(define-data-var shipment-counter uint u0)
(define-data-var carrier-counter uint u0)

;; data maps

;; Carrier registry with reputation scoring
(define-map carriers
  { carrier-id: uint }
  {
    address: principal,
    name: (string-ascii 64),
    license-number: (string-ascii 32),
    reputation-score: uint,
    total-deliveries: uint,
    successful-deliveries: uint,
    is-active: bool,
    registered-at: uint
  }
)

;; Shipment tracking with comprehensive logistics data
(define-map shipments
  { shipment-id: uint }
  {
    supplier: principal,
    recipient: principal,
    carrier-id: uint,
    component-type: (string-ascii 32),
    component-model: (string-ascii 64),
    quantity: uint,
    weight-kg: uint,
    dimensions: (string-ascii 32),
    pickup-location: (string-ascii 128),
    delivery-location: (string-ascii 128),
    status: uint,
    created-at: uint,
    pickup-timestamp: (optional uint),
    delivery-timestamp: (optional uint),
    temperature-range: (string-ascii 16),
    handling-instructions: (string-ascii 256),
    insurance-value: uint,
    is-fragile: bool,
    requires-signature: bool
  }
)

;; GPS tracking with encrypted coordinate hashing
(define-map location-updates
  { shipment-id: uint, update-id: uint }
  {
    timestamp: uint,
    location-hash: (buff 32),
    carrier: principal,
    notes: (optional (string-ascii 128))
  }
)

;; Shipment update counter for location tracking
(define-map shipment-update-counter
  { shipment-id: uint }
  { counter: uint }
)

;; Dispute management
(define-map disputes
  { shipment-id: uint }
  {
    reporter: principal,
    dispute-reason: (string-ascii 256),
    reported-at: uint,
    is-resolved: bool,
    resolution-notes: (optional (string-ascii 256))
  }
)

;; public functions

;; Register a new carrier with verification requirements
(define-public (register-carrier (name (string-ascii 64)) (license-number (string-ascii 32)))
  (let 
    (
      (new-carrier-id (+ (var-get carrier-counter) u1))
    )
    (asserts! (is-none (map-get? carriers { carrier-id: new-carrier-id })) ERR_ALREADY_EXISTS)
    (map-set carriers 
      { carrier-id: new-carrier-id }
      {
        address: tx-sender,
        name: name,
        license-number: license-number,
        reputation-score: u100, ;; Start with neutral reputation
        total-deliveries: u0,
        successful-deliveries: u0,
        is-active: true,
        registered-at: burn-block-height
      }
    )
    (var-set carrier-counter new-carrier-id)
    (print { event: "carrier-registered", carrier-id: new-carrier-id, address: tx-sender })
    (ok new-carrier-id)
  )
)

;; Create a new shipment with comprehensive tracking
(define-public (create-shipment 
    (recipient principal) 
    (carrier-id uint) 
    (component-type (string-ascii 32))
    (component-model (string-ascii 64))
    (quantity uint)
    (weight-kg uint)
    (dimensions (string-ascii 32))
    (pickup-location (string-ascii 128))
    (delivery-location (string-ascii 128))
    (temperature-range (string-ascii 16))
    (handling-instructions (string-ascii 256))
    (insurance-value uint)
    (is-fragile bool)
    (requires-signature bool)
  )
  (let 
    (
      (new-shipment-id (+ (var-get shipment-counter) u1))
      (carrier (map-get? carriers { carrier-id: carrier-id }))
    )
    (asserts! (is-some carrier) ERR_CARRIER_NOT_FOUND)
    (asserts! (get is-active (unwrap-panic carrier)) ERR_INVALID_CARRIER)
    (asserts! (> quantity u0) (err u108))
    (map-set shipments 
      { shipment-id: new-shipment-id }
      {
        supplier: tx-sender,
        recipient: recipient,
        carrier-id: carrier-id,
        component-type: component-type,
        component-model: component-model,
        quantity: quantity,
        weight-kg: weight-kg,
        dimensions: dimensions,
        pickup-location: pickup-location,
        delivery-location: delivery-location,
        status: STATUS_CREATED,
        created-at: burn-block-height,
        pickup-timestamp: none,
        delivery-timestamp: none,
        temperature-range: temperature-range,
        handling-instructions: handling-instructions,
        insurance-value: insurance-value,
        is-fragile: is-fragile,
        requires-signature: requires-signature
      }
    )
    (map-set shipment-update-counter 
      { shipment-id: new-shipment-id }
      { counter: u0 }
    )
    (var-set shipment-counter new-shipment-id)
    (print { event: "shipment-created", shipment-id: new-shipment-id, supplier: tx-sender, carrier-id: carrier-id })
    (ok new-shipment-id)
  )
)

;; Update shipment status with carrier authorization
(define-public (update-shipment-status (shipment-id uint) (new-status uint))
  (let 
    (
      (shipment (map-get? shipments { shipment-id: shipment-id }))
      (carrier-data (map-get? carriers { carrier-id: (get carrier-id (unwrap! shipment ERR_SHIPMENT_NOT_FOUND)) }))
    )
    (asserts! (is-some shipment) ERR_SHIPMENT_NOT_FOUND)
    (asserts! (is-some carrier-data) ERR_CARRIER_NOT_FOUND)
    (asserts! (or (is-eq tx-sender (get supplier (unwrap-panic shipment)))
                  (is-eq tx-sender (get address (unwrap-panic carrier-data))))
              ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-status-transition (get status (unwrap-panic shipment)) new-status) ERR_INVALID_STATUS_TRANSITION)
    (map-set shipments 
      { shipment-id: shipment-id }
      (merge (unwrap-panic shipment) 
        { 
          status: new-status,
          pickup-timestamp: (if (is-eq new-status STATUS_PICKED_UP) 
                              (some burn-block-height) 
                              (get pickup-timestamp (unwrap-panic shipment))),
          delivery-timestamp: (if (is-eq new-status STATUS_DELIVERED) 
                                (some burn-block-height) 
                                (get delivery-timestamp (unwrap-panic shipment)))
        }
      )
    )
    ;; Update carrier reputation on successful delivery
    (begin 
      (if (is-eq new-status STATUS_DELIVERED)
        (try! (update-carrier-reputation (get carrier-id (unwrap-panic shipment)) true))
        u0
      )
      (print { event: "status-updated", shipment-id: shipment-id, new-status: new-status, updated-by: tx-sender })
      (ok true)
    )
  )
)

;; Add GPS location update with encrypted coordinates
(define-public (add-location-update (shipment-id uint) (location-hash (buff 32)) (notes (optional (string-ascii 128))))
  (let 
    (
      (shipment (map-get? shipments { shipment-id: shipment-id }))
      (update-counter (default-to { counter: u0 } (map-get? shipment-update-counter { shipment-id: shipment-id })))
      (new-update-id (+ (get counter update-counter) u1))
      (carrier-data (map-get? carriers { carrier-id: (get carrier-id (unwrap! shipment ERR_SHIPMENT_NOT_FOUND)) }))
    )
    (asserts! (is-some shipment) ERR_SHIPMENT_NOT_FOUND)
    (asserts! (is-some carrier-data) ERR_CARRIER_NOT_FOUND)
    (asserts! (is-eq tx-sender (get address (unwrap-panic carrier-data))) ERR_NOT_AUTHORIZED)
    (asserts! (< (get status (unwrap-panic shipment)) STATUS_DELIVERED) ERR_SHIPMENT_ALREADY_DELIVERED)
    (map-set location-updates
      { shipment-id: shipment-id, update-id: new-update-id }
      {
        timestamp: burn-block-height,
        location-hash: location-hash,
        carrier: tx-sender,
        notes: notes
      }
    )
    (map-set shipment-update-counter
      { shipment-id: shipment-id }
      { counter: new-update-id }
    )
    (print { event: "location-updated", shipment-id: shipment-id, update-id: new-update-id, carrier: tx-sender })
    (ok new-update-id)
  )
)

;; Report dispute for shipment issues
(define-public (report-dispute (shipment-id uint) (dispute-reason (string-ascii 256)))
  (let 
    (
      (shipment (map-get? shipments { shipment-id: shipment-id }))
    )
    (asserts! (is-some shipment) ERR_SHIPMENT_NOT_FOUND)
    (asserts! (or (is-eq tx-sender (get supplier (unwrap-panic shipment)))
                  (is-eq tx-sender (get recipient (unwrap-panic shipment)))) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (map-get? disputes { shipment-id: shipment-id })) ERR_ALREADY_EXISTS)
    (map-set disputes
      { shipment-id: shipment-id }
      {
        reporter: tx-sender,
        dispute-reason: dispute-reason,
        reported-at: burn-block-height,
        is-resolved: false,
        resolution-notes: none
      }
    )
    ;; Update shipment status to disputed
    (map-set shipments
      { shipment-id: shipment-id }
      (merge (unwrap-panic shipment) { status: STATUS_DISPUTED })
    )
    (print { event: "dispute-reported", shipment-id: shipment-id, reporter: tx-sender })
    (ok true)
  )
)

;; Deactivate carrier (owner only)
(define-public (deactivate-carrier (carrier-id uint))
  (let 
    (
      (carrier (map-get? carriers { carrier-id: carrier-id }))
    )
    (asserts! (is-eq tx-sender contract-owner) ERR_NOT_AUTHORIZED)
    (asserts! (is-some carrier) ERR_CARRIER_NOT_FOUND)
    (map-set carriers
      { carrier-id: carrier-id }
      (merge (unwrap-panic carrier) { is-active: false })
    )
    (print { event: "carrier-deactivated", carrier-id: carrier-id })
    (ok true)
  )
)

;; read only functions

;; Get shipment details
(define-read-only (get-shipment-details (shipment-id uint))
  (map-get? shipments { shipment-id: shipment-id })
)

;; Get carrier information
(define-read-only (get-carrier-info (carrier-id uint))
  (map-get? carriers { carrier-id: carrier-id })
)

;; Get location update details
(define-read-only (get-location-update (shipment-id uint) (update-id uint))
  (map-get? location-updates { shipment-id: shipment-id, update-id: update-id })
)

;; Get dispute information
(define-read-only (get-dispute-info (shipment-id uint))
  (map-get? disputes { shipment-id: shipment-id })
)

;; Get shipment counter (total shipments created)
(define-read-only (get-shipment-counter)
  (var-get shipment-counter)
)

;; Get carrier counter (total carriers registered)
(define-read-only (get-carrier-counter)
  (var-get carrier-counter)
)

;; Check if carrier is authorized for shipment
(define-read-only (is-carrier-authorized (shipment-id uint) (carrier-address principal))
  (match (map-get? shipments { shipment-id: shipment-id })
    shipment-data (match (map-get? carriers { carrier-id: (get carrier-id shipment-data) })
                    carrier-data (is-eq carrier-address (get address carrier-data))
                    false)
    false
  )
)

;; private functions

;; Validate status transition logic
(define-private (is-valid-status-transition (current-status uint) (new-status uint))
  (or
    ;; From CREATED to PICKED_UP
    (and (is-eq current-status STATUS_CREATED) (is-eq new-status STATUS_PICKED_UP))
    ;; From PICKED_UP to IN_TRANSIT
    (and (is-eq current-status STATUS_PICKED_UP) (is-eq new-status STATUS_IN_TRANSIT))
    ;; From IN_TRANSIT to OUT_FOR_DELIVERY
    (and (is-eq current-status STATUS_IN_TRANSIT) (is-eq new-status STATUS_OUT_FOR_DELIVERY))
    ;; From OUT_FOR_DELIVERY to DELIVERED
    (and (is-eq current-status STATUS_OUT_FOR_DELIVERY) (is-eq new-status STATUS_DELIVERED))
    ;; Any status can go to DISPUTED
    (is-eq new-status STATUS_DISPUTED)
    ;; From DISPUTED back to previous valid status (manual resolution)
    (and (is-eq current-status STATUS_DISPUTED) (<= new-status STATUS_OUT_FOR_DELIVERY))
  )
)

;; Update carrier reputation based on delivery performance
(define-private (update-carrier-reputation (carrier-id uint) (successful bool))
  (let 
    (
      (carrier (unwrap! (map-get? carriers { carrier-id: carrier-id }) (err u111)))
      (new-total-deliveries (+ (get total-deliveries carrier) u1))
      (new-successful-deliveries (if successful 
                                   (+ (get successful-deliveries carrier) u1)
                                   (get successful-deliveries carrier)))
      ;; Calculate reputation as percentage (0-200 scale)
      (new-reputation (if (> new-total-deliveries u0)
                        (/ (* new-successful-deliveries u200) new-total-deliveries)
                        u100))
    )
    (map-set carriers
      { carrier-id: carrier-id }
      (merge carrier {
        total-deliveries: new-total-deliveries,
        successful-deliveries: new-successful-deliveries,
        reputation-score: new-reputation
      })
    )
    (print { event: "reputation-updated", carrier-id: carrier-id, new-reputation: new-reputation })
    (ok new-reputation)
  )
)

