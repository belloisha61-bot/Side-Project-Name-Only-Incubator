;; title: readme-first-development
;; version: 1.0.0
;; summary: Ships an inspiring README and a robust TODO for future you
;; description: A contract for managing project documentation, README files, and TODO lists
;;              enabling developers to capture vision and track implementation progress

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-status (err u105))

;; Data Variables
(define-data-var project-counter uint u0)
(define-data-var todo-counter uint u0)
(define-data-var readme-version-counter uint u0)

;; Data Maps

;; Projects: stores project metadata and README information
(define-map projects
  { project-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    readme-content: (string-utf8 2000),
    vision: (string-utf8 500),
    created-at: uint,
    updated-at: uint,
    status: (string-ascii 20),
    is-active: bool
  }
)

;; TODO Items: tracks tasks for each project
(define-map todo-items
  { todo-id: uint }
  {
    project-id: uint,
    description: (string-utf8 500),
    priority: uint,
    completed: bool,
    created-at: uint,
    completed-at: (optional uint),
    assigned-to: (optional principal)
  }
)

;; README Versions: version control for README updates
(define-map readme-versions
  { version-id: uint }
  {
    project-id: uint,
    content: (string-utf8 2000),
    version-number: uint,
    created-at: uint,
    created-by: principal,
    change-summary: (string-utf8 200)
  }
)

;; Project Members: tracks who can contribute to projects
(define-map project-members
  { project-id: uint, member: principal }
  { can-edit: bool, joined-at: uint }
)

;; User Projects: maps users to their projects for quick lookup
(define-map user-project-count
  { user: principal }
  { count: uint }
)

;; Public Functions

;; Create a new project with README
(define-public (create-project (name (string-ascii 100)) 
                               (readme (string-utf8 2000)) 
                               (vision (string-utf8 500)))
  (let
    (
      (new-project-id (+ (var-get project-counter) u1))
      (current-block burn-block-height)
    )
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (> (len readme) u0) err-invalid-input)
    
    ;; Create the project
    (map-set projects
      { project-id: new-project-id }
      {
        owner: tx-sender,
        name: name,
        readme-content: readme,
        vision: vision,
        created-at: current-block,
        updated-at: current-block,
        status: "active",
        is-active: true
      }
    )
    
    ;; Add owner as member
    (map-set project-members
      { project-id: new-project-id, member: tx-sender }
      { can-edit: true, joined-at: current-block }
    )
    
    ;; Update counters
    (var-set project-counter new-project-id)
    
    ;; Update user project count
    (update-user-project-count tx-sender)
    
    (ok new-project-id)
  )
)

;; Update README content and create version
(define-public (update-readme (project-id uint) 
                              (new-content (string-utf8 2000))
                              (change-summary (string-utf8 200)))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (new-version-id (+ (var-get readme-version-counter) u1))
      (current-block burn-block-height)
    )
    (asserts! (is-project-member-with-edit project-id tx-sender) err-unauthorized)
    (asserts! (> (len new-content) u0) err-invalid-input)
    
    ;; Create version history
    (map-set readme-versions
      { version-id: new-version-id }
      {
        project-id: project-id,
        content: (get readme-content project),
        version-number: new-version-id,
        created-at: current-block,
        created-by: tx-sender,
        change-summary: change-summary
      }
    )
    
    ;; Update project with new README
    (map-set projects
      { project-id: project-id }
      (merge project { 
        readme-content: new-content,
        updated-at: current-block
      })
    )
    
    (var-set readme-version-counter new-version-id)
    (ok new-version-id)
  )
)

;; Add a TODO item to a project
(define-public (add-todo (project-id uint) 
                        (description (string-utf8 500)) 
                        (priority uint))
  (let
    (
      (new-todo-id (+ (var-get todo-counter) u1))
      (current-block burn-block-height)
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
    )
    (asserts! (is-project-member-with-edit project-id tx-sender) err-unauthorized)
    (asserts! (> (len description) u0) err-invalid-input)
    (asserts! (<= priority u5) err-invalid-input)
    
    (map-set todo-items
      { todo-id: new-todo-id }
      {
        project-id: project-id,
        description: description,
        priority: priority,
        completed: false,
        created-at: current-block,
        completed-at: none,
        assigned-to: none
      }
    )
    
    (var-set todo-counter new-todo-id)
    (ok new-todo-id)
  )
)

;; Mark TODO as completed
(define-public (complete-todo (todo-id uint))
  (let
    (
      (todo (unwrap! (map-get? todo-items { todo-id: todo-id }) err-not-found))
      (project-id (get project-id todo))
      (current-block burn-block-height)
    )
    (asserts! (is-project-member-with-edit project-id tx-sender) err-unauthorized)
    (asserts! (not (get completed todo)) err-invalid-status)
    
    (map-set todo-items
      { todo-id: todo-id }
      (merge todo { 
        completed: true,
        completed-at: (some current-block)
      })
    )
    (ok true)
  )
)

;; Add member to project
(define-public (add-project-member (project-id uint) (member principal) (can-edit bool))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (current-block burn-block-height)
    )
    (asserts! (is-eq tx-sender (get owner project)) err-owner-only)
    
    (map-set project-members
      { project-id: project-id, member: member }
      { can-edit: can-edit, joined-at: current-block }
    )
    (ok true)
  )
)

;; Update project status
(define-public (update-project-status (project-id uint) (new-status (string-ascii 20)))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner project)) err-owner-only)
    
    (map-set projects
      { project-id: project-id }
      (merge project { 
        status: new-status,
        updated-at: burn-block-height
      })
    )
    (ok true)
  )
)

;; Read-Only Functions

;; Get project details
(define-read-only (get-project (project-id uint))
  (ok (map-get? projects { project-id: project-id }))
)

;; Get TODO item
(define-read-only (get-todo (todo-id uint))
  (ok (map-get? todo-items { todo-id: todo-id }))
)

;; Get README version
(define-read-only (get-readme-version (version-id uint))
  (ok (map-get? readme-versions { version-id: version-id }))
)

;; Check if user is project member with edit rights
(define-read-only (is-project-member-with-edit (project-id uint) (user principal))
  (match (map-get? project-members { project-id: project-id, member: user })
    member-data (get can-edit member-data)
    false
  )
)

;; Get project member status
(define-read-only (get-project-member (project-id uint) (member principal))
  (ok (map-get? project-members { project-id: project-id, member: member }))
)

;; Get total number of projects
(define-read-only (get-project-count)
  (ok (var-get project-counter))
)

;; Get total number of TODOs
(define-read-only (get-todo-count)
  (ok (var-get todo-counter))
)

;; Get user's project count
(define-read-only (get-user-projects (user principal))
  (ok (map-get? user-project-count { user: user }))
)

;; Private Functions

;; Update user project count
(define-private (update-user-project-count (user principal))
  (let
    (
      (current-count (default-to { count: u0 } 
                       (map-get? user-project-count { user: user })))
    )
    (map-set user-project-count
      { user: user }
      { count: (+ (get count current-count) u1) }
    )
  )
)

