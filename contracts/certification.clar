;; Certification Contract
;; Manages sustainability certifications, quality assurance, and compliance verification

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-CERTIFICATE-NOT-FOUND (err u401))
(define-constant ERR-INVALID-INPUT (err u402))
(define-constant ERR-CERTIFICATE-EXPIRED (err u403))
(define-constant ERR-INVALID-AUTHORITY (err u404))
(define-constant ERR-CERTIFICATE-ALREADY-EXISTS (err u405))
(define-constant ERR-INSUFFICIENT-SCORE (err u406))
(define-constant ERR-AUDIT-NOT-FOUND (err u407))
(define-constant ERR-INVALID-RENEWAL (err u408))

;; Data Variables
(define-data-var next-certificate-id uint u1)
(define-data-var next-audit-id uint u1)
(define-data-var next-standard-id uint u1)

;; Data Maps
(define-map certification-authorities
  { authority-id: principal }
  {
    name: (string-ascii 100),
    accreditation-level: uint,
    authorized-standards: (list 20 (string-ascii 50)),
    registration-date: uint,
    status: (string-ascii 20),
    contact-info: (string-ascii 200)
  }
)

(define-map certification-standards
  { standard-id: uint }
  {
    name: (string-ascii 50),
    category: (string-ascii 30),
    description: (string-ascii 300),
    minimum-score: uint,
    validity-period: uint,
    renewal-period: uint,
    audit-requirements: (list 10 (string-ascii 100)),
    created-by: principal,
    active: bool
  }
)

(define-map certificates
  { certificate-id: uint }
  {
    holder: principal,
    holder-type: (string-ascii 20),
    holder-id: uint,
    standard-id: uint,
    issuing-authority: principal,
    issue-date: uint,
    expiry-date: uint,
    certificate-status: (string-ascii 20),
    audit-score: uint,
    conditions: (list 10 (string-ascii 100)),
    certificate-hash: (string-ascii 64),
    renewal-count: uint
  }
)

(define-map compliance-audits
  { audit-id: uint }
  {
    target-entity: principal,
    target-type: (string-ascii 20),
    target-id: uint,
    auditor: principal,
    standard-id: uint,
    audit-date: uint,
    overall-score: uint,
    category-scores: (list 10 { category: (string-ascii 30), score: uint }),
    findings: (list 20 (string-ascii 200)),
    recommendations: (list 10 (string-ascii 200)),
    compliance-status: (string-ascii 20),
    follow-up-required: bool,
    follow-up-date: (optional uint)
  }
)

(define-map entity-certifications
  { entity: principal, entity-type: (string-ascii 20) }
  { certificate-ids: (list 20 uint) }
)

(define-map certificate-renewals
  { original-certificate-id: uint }
  {
    renewal-certificate-id: uint,
    renewal-date: uint,
    changes-made: (list 10 (string-ascii 100))
  }
)

;; Authorization Functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-authorized-authority (authority principal))
  (is-some (map-get? certification-authorities { authority-id: authority }))
)

(define-private (is-qualified-auditor (auditor principal))
  ;; In a real implementation, this would check auditor qualifications
  (or (is-contract-owner) (is-authorized-authority auditor))
)

;; Authority Management Functions
(define-public (register-certification-authority (name (string-ascii 100)) (accreditation-level uint) (authorized-standards (list 20 (string-ascii 50))) (contact-info (string-ascii 200)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (<= accreditation-level u5) ERR-INVALID-INPUT)

    (map-set certification-authorities
      { authority-id: tx-sender }
      {
        name: name,
        accreditation-level: accreditation-level,
        authorized-standards: authorized-standards,
        registration-date: block-height,
        status: "active",
        contact-info: contact-info
      }
    )
    (ok true)
  )
)

;; Standards Management Functions
(define-public (create-certification-standard (name (string-ascii 50)) (category (string-ascii 30)) (description (string-ascii 300)) (minimum-score uint) (validity-period uint) (renewal-period uint) (audit-requirements (list 10 (string-ascii 100))))
  (let
    (
      (standard-id (var-get next-standard-id))
    )
    (asserts! (is-authorized-authority tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (<= minimum-score u100) ERR-INVALID-INPUT)
    (asserts! (> validity-period u0) ERR-INVALID-INPUT)

    (map-set certification-standards
      { standard-id: standard-id }
      {
        name: name,
        category: category,
        description: description,
        minimum-score: minimum-score,
        validity-period: validity-period,
        renewal-period: renewal-period,
        audit-requirements: audit-requirements,
        created-by: tx-sender,
        active: true
      }
    )

    (var-set next-standard-id (+ standard-id u1))
    (ok standard-id)
  )
)

;; Audit Functions
(define-public (conduct-compliance-audit (target-entity principal) (target-type (string-ascii 20)) (target-id uint) (standard-id uint) (overall-score uint) (category-scores (list 10 { category: (string-ascii 30), score: uint })) (findings (list 20 (string-ascii 200))) (recommendations (list 10 (string-ascii 200))))
  (let
    (
      (audit-id (var-get next-audit-id))
      (standard-data (unwrap! (map-get? certification-standards { standard-id: standard-id }) ERR-CERTIFICATE-NOT-FOUND))
      (compliance-status (if (>= overall-score (get minimum-score standard-data)) "compliant" "non-compliant"))
    )
    (asserts! (is-qualified-auditor tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (<= overall-score u100) ERR-INVALID-INPUT)
    (asserts! (get active standard-data) ERR-INVALID-INPUT)

    (map-set compliance-audits
      { audit-id: audit-id }
      {
        target-entity: target-entity,
        target-type: target-type,
        target-id: target-id,
        auditor: tx-sender,
        standard-id: standard-id,
        audit-date: block-height,
        overall-score: overall-score,
        category-scores: category-scores,
        findings: findings,
        recommendations: recommendations,
        compliance-status: compliance-status,
        follow-up-required: (< overall-score (get minimum-score standard-data)),
        follow-up-date: (if (< overall-score (get minimum-score standard-data))
                          (some (+ block-height u2160)) ;; 30 days
                          none)
      }
    )

    (var-set next-audit-id (+ audit-id u1))
    (ok audit-id)
  )
)

;; Certificate Issuance Functions
(define-public (issue-certificate (holder principal) (holder-type (string-ascii 20)) (holder-id uint) (standard-id uint) (audit-score uint) (conditions (list 10 (string-ascii 100))) (certificate-hash (string-ascii 64)))
  (let
    (
      (certificate-id (var-get next-certificate-id))
      (standard-data (unwrap! (map-get? certification-standards { standard-id: standard-id }) ERR-CERTIFICATE-NOT-FOUND))
      (expiry-date (+ block-height (get validity-period standard-data)))
    )
    (asserts! (is-authorized-authority tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (>= audit-score (get minimum-score standard-data)) ERR-INSUFFICIENT-SCORE)
    (asserts! (get active standard-data) ERR-INVALID-INPUT)

    (map-set certificates
      { certificate-id: certificate-id }
      {
        holder: holder,
        holder-type: holder-type,
        holder-id: holder-id,
        standard-id: standard-id,
        issuing-authority: tx-sender,
        issue-date: block-height,
        expiry-date: expiry-date,
        certificate-status: "active",
        audit-score: audit-score,
        conditions: conditions,
        certificate-hash: certificate-hash,
        renewal-count: u0
      }
    )

    ;; Update entity certifications
    (match (map-get? entity-certifications { entity: holder, entity-type: holder-type })
      existing-certs
        (map-set entity-certifications
          { entity: holder, entity-type: holder-type }
          { certificate-ids: (unwrap-panic (as-max-len? (append (get certificate-ids existing-certs) certificate-id) u20)) }
        )
      (map-set entity-certifications
        { entity: holder, entity-type: holder-type }
        { certificate-ids: (list certificate-id) }
      )
    )

    (var-set next-certificate-id (+ certificate-id u1))
    (ok certificate-id)
  )
)

(define-public (renew-certificate (original-certificate-id uint) (new-audit-score uint) (changes-made (list 10 (string-ascii 100))))
  (let
    (
      (original-cert (unwrap! (map-get? certificates { certificate-id: original-certificate-id }) ERR-CERTIFICATE-NOT-FOUND))
      (standard-data (unwrap! (map-get? certification-standards { standard-id: (get standard-id original-cert) }) ERR-CERTIFICATE-NOT-FOUND))
      (new-certificate-id (var-get next-certificate-id))
      (new-expiry-date (+ block-height (get validity-period standard-data)))
    )
    (asserts! (is-authorized-authority tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get issuing-authority original-cert) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (>= new-audit-score (get minimum-score standard-data)) ERR-INSUFFICIENT-SCORE)
    (asserts! (>= block-height (- (get expiry-date original-cert) (get renewal-period standard-data))) ERR-INVALID-RENEWAL)

    ;; Mark original certificate as renewed
    (map-set certificates
      { certificate-id: original-certificate-id }
      (merge original-cert { certificate-status: "renewed" })
    )

    ;; Create new certificate
    (map-set certificates
      { certificate-id: new-certificate-id }
      (merge original-cert
        {
          issue-date: block-height,
          expiry-date: new-expiry-date,
          certificate-status: "active",
          audit-score: new-audit-score,
          renewal-count: (+ (get renewal-count original-cert) u1)
        }
      )
    )

    ;; Record renewal
    (map-set certificate-renewals
      { original-certificate-id: original-certificate-id }
      {
        renewal-certificate-id: new-certificate-id,
        renewal-date: block-height,
        changes-made: changes-made
      }
    )

    (var-set next-certificate-id (+ new-certificate-id u1))
    (ok new-certificate-id)
  )
)

(define-public (revoke-certificate (certificate-id uint) (reason (string-ascii 200)))
  (let
    (
      (certificate-data (unwrap! (map-get? certificates { certificate-id: certificate-id }) ERR-CERTIFICATE-NOT-FOUND))
    )
    (asserts! (is-authorized-authority tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get issuing-authority certificate-data) tx-sender) ERR-NOT-AUTHORIZED)

    (map-set certificates
      { certificate-id: certificate-id }
      (merge certificate-data { certificate-status: "revoked" })
    )
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-certificate (certificate-id uint))
  (map-get? certificates { certificate-id: certificate-id })
)

(define-read-only (get-certification-standard (standard-id uint))
  (map-get? certification-standards { standard-id: standard-id })
)

(define-read-only (get-audit (audit-id uint))
  (map-get? compliance-audits { audit-id: audit-id })
)

(define-read-only (get-entity-certifications (entity principal) (entity-type (string-ascii 20)))
  (map-get? entity-certifications { entity: entity, entity-type: entity-type })
)

(define-read-only (is-certificate-valid (certificate-id uint))
  (match (map-get? certificates { certificate-id: certificate-id })
    cert-data
      (and
        (is-eq (get certificate-status cert-data) "active")
        (< block-height (get expiry-date cert-data))
      )
    false
  )
)

(define-read-only (get-certificate-authority (authority-id principal))
  (map-get? certification-authorities { authority-id: authority-id })
)

;; Administrative Functions
(define-read-only (get-contract-info)
  {
    owner: CONTRACT-OWNER,
    next-certificate-id: (var-get next-certificate-id),
    next-audit-id: (var-get next-audit-id),
    next-standard-id: (var-get next-standard-id)
  }
)
