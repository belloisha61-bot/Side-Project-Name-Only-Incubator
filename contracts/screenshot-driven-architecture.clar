;; title: screenshot-driven-architecture
;; version: 1.0.0
;; summary: Collects Dribbble shots until they form a microservice mesh
;; description: A contract for managing visual design assets, linking them to architectural
;;              components, and tracking the evolution from design to implementation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-input (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-invalid-status (err u205))
(define-constant err-max-assets-reached (err u206))

;; Data Variables
(define-data-var asset-counter uint u0)
(define-data-var service-counter uint u0)
(define-data-var architecture-counter uint u0)
(define-data-var max-assets-per-service uint u50)

;; Data Maps

;; Design Assets: stores screenshot/design references
(define-map design-assets
  { asset-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    url: (string-utf8 500),
    description: (string-utf8 500),
    source-platform: (string-ascii 50),
    tags: (list 10 (string-ascii 50)),
    created-at: uint,
    updated-at: uint,
    is-active: bool
  }
)

;; Microservices: architectural components derived from designs
(define-map microservices
  { service-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    description: (string-utf8 500),
    service-type: (string-ascii 50),
    status: (string-ascii 20),
    design-asset-ids: (list 20 uint),
    created-at: uint,
    updated-at: uint,
    implementation-progress: uint,
    is-deployed: bool
  }
)

;; Architectures: complete system architectures combining multiple services
(define-map architectures
  { architecture-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    description: (string-utf8 1000),
    service-ids: (list 30 uint),
    created-at: uint,
    updated-at: uint,
    version: uint,
    status: (string-ascii 20)
  }
)

;; Asset to Service Mapping: links designs to services
(define-map asset-service-links
  { asset-id: uint, service-id: uint }
  {
    linked-at: uint,
    linked-by: principal,
    implementation-notes: (string-utf8 300)
  }
)

;; Service Contributors: tracks who can modify services
(define-map service-contributors
  { service-id: uint, contributor: principal }
  {
    role: (string-ascii 30),
    joined-at: uint,
    can-modify: bool
  }
)

;; Asset Metadata: additional information about assets
(define-map asset-metadata
  { asset-id: uint }
  {
    color-palette: (list 5 (string-ascii 7)),
    component-count: uint,
    complexity-score: uint,
    inspiration-rating: uint
  }
)

;; User Statistics
(define-map user-stats
  { user: principal }
  {
    assets-created: uint,
    services-created: uint,
    architectures-created: uint
  }
)

;; Public Functions

;; Add a new design asset
(define-public (add-design-asset 
                (name (string-ascii 100))
                (url (string-utf8 500))
                (description (string-utf8 500))
                (source-platform (string-ascii 50))
                (tags (list 10 (string-ascii 50))))
  (let
    (
      (new-asset-id (+ (var-get asset-counter) u1))
      (current-block burn-block-height)
    )
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (> (len url) u0) err-invalid-input)
    
    (map-set design-assets
      { asset-id: new-asset-id }
      {
        owner: tx-sender,
        name: name,
        url: url,
        description: description,
        source-platform: source-platform,
        tags: tags,
        created-at: current-block,
        updated-at: current-block,
        is-active: true
      }
    )
    
    (var-set asset-counter new-asset-id)
    (update-user-stats tx-sender "asset")
    (ok new-asset-id)
  )
)

;; Create a microservice from design assets
(define-public (create-microservice
                (name (string-ascii 100))
                (description (string-utf8 500))
                (service-type (string-ascii 50))
                (design-asset-ids (list 20 uint)))
  (let
    (
      (new-service-id (+ (var-get service-counter) u1))
      (current-block burn-block-height)
    )
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (> (len description) u0) err-invalid-input)
    
    (map-set microservices
      { service-id: new-service-id }
      {
        owner: tx-sender,
        name: name,
        description: description,
        service-type: service-type,
        status: "planning",
        design-asset-ids: design-asset-ids,
        created-at: current-block,
        updated-at: current-block,
        implementation-progress: u0,
        is-deployed: false
      }
    )
    
    ;; Add owner as contributor
    (map-set service-contributors
      { service-id: new-service-id, contributor: tx-sender }
      {
        role: "owner",
        joined-at: current-block,
        can-modify: true
      }
    )
    
    (var-set service-counter new-service-id)
    (update-user-stats tx-sender "service")
    (ok new-service-id)
  )
)

;; Link design asset to service
(define-public (link-asset-to-service
                (asset-id uint)
                (service-id uint)
                (implementation-notes (string-utf8 300)))
  (let
    (
      (asset (unwrap! (map-get? design-assets { asset-id: asset-id }) err-not-found))
      (service (unwrap! (map-get? microservices { service-id: service-id }) err-not-found))
      (current-block burn-block-height)
    )
    (asserts! (is-service-contributor service-id tx-sender) err-unauthorized)
    
    (map-set asset-service-links
      { asset-id: asset-id, service-id: service-id }
      {
        linked-at: current-block,
        linked-by: tx-sender,
        implementation-notes: implementation-notes
      }
    )
    (ok true)
  )
)

;; Update microservice implementation progress
(define-public (update-service-progress (service-id uint) (progress uint))
  (let
    (
      (service (unwrap! (map-get? microservices { service-id: service-id }) err-not-found))
      (current-block burn-block-height)
    )
    (asserts! (is-service-contributor service-id tx-sender) err-unauthorized)
    (asserts! (<= progress u100) err-invalid-input)
    
    (map-set microservices
      { service-id: service-id }
      (merge service {
        implementation-progress: progress,
        updated-at: current-block
      })
    )
    (ok true)
  )
)

;; Create an architecture from multiple services
(define-public (create-architecture
                (name (string-ascii 100))
                (description (string-utf8 1000))
                (service-ids (list 30 uint)))
  (let
    (
      (new-architecture-id (+ (var-get architecture-counter) u1))
      (current-block burn-block-height)
    )
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (> (len service-ids) u0) err-invalid-input)
    
    (map-set architectures
      { architecture-id: new-architecture-id }
      {
        owner: tx-sender,
        name: name,
        description: description,
        service-ids: service-ids,
        created-at: current-block,
        updated-at: current-block,
        version: u1,
        status: "draft"
      }
    )
    
    (var-set architecture-counter new-architecture-id)
    (update-user-stats tx-sender "architecture")
    (ok new-architecture-id)
  )
)

;; Deploy microservice
(define-public (deploy-service (service-id uint))
  (let
    (
      (service (unwrap! (map-get? microservices { service-id: service-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner service)) err-owner-only)
    (asserts! (>= (get implementation-progress service) u80) err-invalid-status)
    
    (map-set microservices
      { service-id: service-id }
      (merge service {
        is-deployed: true,
        status: "deployed",
        updated-at: burn-block-height
      })
    )
    (ok true)
  )
)

;; Add asset metadata
(define-public (add-asset-metadata
                (asset-id uint)
                (color-palette (list 5 (string-ascii 7)))
                (component-count uint)
                (complexity-score uint)
                (inspiration-rating uint))
  (let
    (
      (asset (unwrap! (map-get? design-assets { asset-id: asset-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner asset)) err-owner-only)
    (asserts! (<= complexity-score u10) err-invalid-input)
    (asserts! (<= inspiration-rating u10) err-invalid-input)
    
    (map-set asset-metadata
      { asset-id: asset-id }
      {
        color-palette: color-palette,
        component-count: component-count,
        complexity-score: complexity-score,
        inspiration-rating: inspiration-rating
      }
    )
    (ok true)
  )
)

;; Add service contributor
(define-public (add-service-contributor
                (service-id uint)
                (contributor principal)
                (role (string-ascii 30)))
  (let
    (
      (service (unwrap! (map-get? microservices { service-id: service-id }) err-not-found))
      (current-block burn-block-height)
    )
    (asserts! (is-eq tx-sender (get owner service)) err-owner-only)
    
    (map-set service-contributors
      { service-id: service-id, contributor: contributor }
      {
        role: role,
        joined-at: current-block,
        can-modify: true
      }
    )
    (ok true)
  )
)

;; Update architecture status
(define-public (update-architecture-status
                (architecture-id uint)
                (new-status (string-ascii 20)))
  (let
    (
      (architecture (unwrap! (map-get? architectures { architecture-id: architecture-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner architecture)) err-owner-only)
    
    (map-set architectures
      { architecture-id: architecture-id }
      (merge architecture {
        status: new-status,
        updated-at: burn-block-height
      })
    )
    (ok true)
  )
)

;; Read-Only Functions

;; Get design asset
(define-read-only (get-design-asset (asset-id uint))
  (ok (map-get? design-assets { asset-id: asset-id }))
)

;; Get microservice
(define-read-only (get-microservice (service-id uint))
  (ok (map-get? microservices { service-id: service-id }))
)

;; Get architecture
(define-read-only (get-architecture (architecture-id uint))
  (ok (map-get? architectures { architecture-id: architecture-id }))
)

;; Get asset-service link
(define-read-only (get-asset-service-link (asset-id uint) (service-id uint))
  (ok (map-get? asset-service-links { asset-id: asset-id, service-id: service-id }))
)

;; Get asset metadata
(define-read-only (get-asset-metadata (asset-id uint))
  (ok (map-get? asset-metadata { asset-id: asset-id }))
)

;; Check if user is service contributor
(define-read-only (is-service-contributor (service-id uint) (user principal))
  (match (map-get? service-contributors { service-id: service-id, contributor: user })
    contributor-data (get can-modify contributor-data)
    false
  )
)

;; Get service contributor info
(define-read-only (get-service-contributor (service-id uint) (contributor principal))
  (ok (map-get? service-contributors { service-id: service-id, contributor: contributor }))
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-stats { user: user }))
)

;; Get counters
(define-read-only (get-asset-count)
  (ok (var-get asset-counter))
)

(define-read-only (get-service-count)
  (ok (var-get service-counter))
)

(define-read-only (get-architecture-count)
  (ok (var-get architecture-counter))
)

;; Private Functions

;; Update user statistics
(define-private (update-user-stats (user principal) (stat-type (string-ascii 20)))
  (let
    (
      (current-stats (default-to 
                       { assets-created: u0, services-created: u0, architectures-created: u0 }
                       (map-get? user-stats { user: user })))
    )
    (if (is-eq stat-type "asset")
      (map-set user-stats
        { user: user }
        (merge current-stats { assets-created: (+ (get assets-created current-stats) u1) }))
      (if (is-eq stat-type "service")
        (map-set user-stats
          { user: user }
          (merge current-stats { services-created: (+ (get services-created current-stats) u1) }))
        (map-set user-stats
          { user: user }
          (merge current-stats { architectures-created: (+ (get architectures-created current-stats) u1) }))
      )
    )
  )
)

