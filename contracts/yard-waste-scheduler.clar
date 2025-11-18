;; Municipal Residential Yard Waste Collection Scheduling
;; A smart contract for coordinating seasonal yard waste pickup, tracking volumes, and managing composting programs

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-inactive (err u105))

;; Data Variables
(define-data-var season-counter uint u0)
(define-data-var route-counter uint u0)
(define-data-var collection-counter uint u0)
(define-data-var total-volume-collected uint u0)
(define-data-var total-composted uint u0)

;; Data Maps
(define-map seasons
    { season-id: uint }
    {
        name: (string-ascii 50),
        start-block: uint,
        end-block: uint,
        active: bool,
        frequency: uint
    }
)

(define-map routes
    { route-id: uint }
    {
        name: (string-ascii 50),
        zone: (string-ascii 50),
        season-id: uint,
        active: bool,
        assigned-vehicle: (string-ascii 30),
        total-stops: uint
    }
)

(define-map collections
    { collection-id: uint }
    {
        route-id: uint,
        collector: principal,
        block-height: uint,
        volume-collected: uint,
        composted-volume: uint,
        completed: bool
    }
)

(define-map resident-registrations
    { resident: principal }
    {
        address: (string-ascii 100),
        zone: (string-ascii 50),
        registered-block: uint,
        active: bool
    }
)

(define-map route-schedules
    { route-id: uint, schedule-block: uint }
    {
        scheduled: bool,
        completed: bool,
        notes: (string-ascii 200)
    }
)

(define-map composting-facilities
    { facility-id: uint }
    {
        name: (string-ascii 100),
        capacity: uint,
        current-volume: uint,
        active: bool
    }
)

;; Read-only Functions
(define-read-only (get-season (season-id uint))
    (ok (map-get? seasons { season-id: season-id }))
)

(define-read-only (get-route (route-id uint))
    (ok (map-get? routes { route-id: route-id }))
)

(define-read-only (get-collection (collection-id uint))
    (ok (map-get? collections { collection-id: collection-id }))
)

(define-read-only (get-resident-info (resident principal))
    (ok (map-get? resident-registrations { resident: resident }))
)

(define-read-only (get-route-schedule (route-id uint) (schedule-block uint))
    (ok (map-get? route-schedules { route-id: route-id, schedule-block: schedule-block }))
)

(define-read-only (get-total-volume-collected)
    (ok (var-get total-volume-collected))
)

(define-read-only (get-total-composted)
    (ok (var-get total-composted))
)

(define-read-only (get-composting-facility (facility-id uint))
    (ok (map-get? composting-facilities { facility-id: facility-id }))
)

(define-read-only (get-season-counter)
    (ok (var-get season-counter))
)

(define-read-only (get-route-counter)
    (ok (var-get route-counter))
)

(define-read-only (get-collection-counter)
    (ok (var-get collection-counter))
)

;; Public Functions

;; Initialize a new collection season
(define-public (initialize-season (name (string-ascii 50)) (start-block uint) (end-block uint) (frequency uint))
    (let
        (
            (new-season-id (+ (var-get season-counter) u1))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (< start-block end-block) err-invalid-input)
        (asserts! (> frequency u0) err-invalid-input)
        
        (map-set seasons
            { season-id: new-season-id }
            {
                name: name,
                start-block: start-block,
                end-block: end-block,
                active: true,
                frequency: frequency
            }
        )
        (var-set season-counter new-season-id)
        (ok new-season-id)
    )
)

;; Create a new pickup route
(define-public (create-route (name (string-ascii 50)) (zone (string-ascii 50)) (season-id uint) (vehicle (string-ascii 30)) (stops uint))
    (let
        (
            (new-route-id (+ (var-get route-counter) u1))
            (season-data (unwrap! (map-get? seasons { season-id: season-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get active season-data) err-inactive)
        (asserts! (> stops u0) err-invalid-input)
        
        (map-set routes
            { route-id: new-route-id }
            {
                name: name,
                zone: zone,
                season-id: season-id,
                active: true,
                assigned-vehicle: vehicle,
                total-stops: stops
            }
        )
        (var-set route-counter new-route-id)
        (ok new-route-id)
    )
)

;; Register a resident for collection services
(define-public (register-resident (address (string-ascii 100)) (zone (string-ascii 50)))
    (let
        (
            (existing (map-get? resident-registrations { resident: tx-sender }))
        )
        (asserts! (is-none existing) err-already-exists)
        
        (map-set resident-registrations
            { resident: tx-sender }
            {
                address: address,
                zone: zone,
                registered-block: block-height,
                active: true
            }
        )
        (ok true)
    )
)

;; Schedule a collection for a route
(define-public (assign-schedule (route-id uint) (schedule-block uint) (notes (string-ascii 200)))
    (let
        (
            (route-data (unwrap! (map-get? routes { route-id: route-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get active route-data) err-inactive)
        (asserts! (> schedule-block block-height) err-invalid-input)
        
        (map-set route-schedules
            { route-id: route-id, schedule-block: schedule-block }
            {
                scheduled: true,
                completed: false,
                notes: notes
            }
        )
        (ok true)
    )
)

;; Record a completed collection
(define-public (record-collection (route-id uint) (volume uint) (composted uint))
    (let
        (
            (new-collection-id (+ (var-get collection-counter) u1))
            (route-data (unwrap! (map-get? routes { route-id: route-id }) err-not-found))
        )
        (asserts! (get active route-data) err-inactive)
        (asserts! (>= volume composted) err-invalid-input)
        
        (map-set collections
            { collection-id: new-collection-id }
            {
                route-id: route-id,
                collector: tx-sender,
                block-height: block-height,
                volume-collected: volume,
                composted-volume: composted,
                completed: true
            }
        )
        
        (var-set collection-counter new-collection-id)
        (var-set total-volume-collected (+ (var-get total-volume-collected) volume))
        (var-set total-composted (+ (var-get total-composted) composted))
        (ok new-collection-id)
    )
)

;; Update route status
(define-public (update-route-status (route-id uint) (active bool))
    (let
        (
            (route-data (unwrap! (map-get? routes { route-id: route-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set routes
            { route-id: route-id }
            (merge route-data { active: active })
        )
        (ok true)
    )
)

;; Update season status
(define-public (update-season-status (season-id uint) (active bool))
    (let
        (
            (season-data (unwrap! (map-get? seasons { season-id: season-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set seasons
            { season-id: season-id }
            (merge season-data { active: active })
        )
        (ok true)
    )
)

;; Mark route schedule as completed
(define-public (mark-schedule-complete (route-id uint) (schedule-block uint))
    (let
        (
            (schedule-data (unwrap! (map-get? route-schedules { route-id: route-id, schedule-block: schedule-block }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get scheduled schedule-data) err-not-found)
        
        (map-set route-schedules
            { route-id: route-id, schedule-block: schedule-block }
            (merge schedule-data { completed: true })
        )
        (ok true)
    )
)

;; Register a composting facility
(define-public (register-composting-facility (facility-id uint) (name (string-ascii 100)) (capacity uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-none (map-get? composting-facilities { facility-id: facility-id })) err-already-exists)
        (asserts! (> capacity u0) err-invalid-input)
        
        (map-set composting-facilities
            { facility-id: facility-id }
            {
                name: name,
                capacity: capacity,
                current-volume: u0,
                active: true
            }
        )
        (ok true)
    )
)

;; Update composting facility volume
(define-public (update-facility-volume (facility-id uint) (volume-change uint))
    (let
        (
            (facility-data (unwrap! (map-get? composting-facilities { facility-id: facility-id }) err-not-found))
            (new-volume (+ (get current-volume facility-data) volume-change))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get active facility-data) err-inactive)
        (asserts! (<= new-volume (get capacity facility-data)) err-invalid-input)
        
        (map-set composting-facilities
            { facility-id: facility-id }
            (merge facility-data { current-volume: new-volume })
        )
        (ok new-volume)
    )
)

