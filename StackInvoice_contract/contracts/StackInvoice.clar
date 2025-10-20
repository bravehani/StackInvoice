;; title: StackInvoice
;; version: 1.0.0
;; summary: Core invoicing protocol with automated payment tracking, due date enforcement, and multi-currency support
;; description: A comprehensive invoicing system that allows users to create invoices, track payments,
;;              enforce due dates with late fees, and support multiple currencies on the Stacks blockchain

;; traits
;;

;; token definitions
;;

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-paid (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-invalid-date (err u105))
(define-constant err-insufficient-payment (err u106))
(define-constant err-invoice-cancelled (err u107))
(define-constant err-invalid-currency (err u108))

;; Invoice status constants
(define-constant status-pending u0)
(define-constant status-paid u1)
(define-constant status-overdue u2)
(define-constant status-cancelled u3)

;; Supported currencies
(define-constant currency-stx u0)
(define-constant currency-usda u1)
(define-constant currency-custom u2)

;; data vars
;;
(define-data-var invoice-nonce uint u0)
(define-data-var platform-fee-percentage uint u100) ;; 1% (in basis points: 100 = 1%)
(define-data-var late-fee-percentage uint u500) ;; 5% late fee
(define-data-var platform-fee-collector principal contract-owner)

;; data maps
;;

;; Invoice details
(define-map invoices
    uint
    {
        issuer: principal,
        recipient: principal,
        amount: uint,
        currency: uint,
        due-date: uint,
        created-at: uint,
        status: uint,
        description: (string-ascii 256),
        late-fee-applied: bool,
        paid-amount: uint,
        paid-at: (optional uint)
    }
)

;; Payment history tracking
(define-map payments
    { invoice-id: uint, payment-index: uint }
    {
        payer: principal,
        amount: uint,
        paid-at: uint,
        currency: uint
    }
)

;; Track payment count per invoice
(define-map invoice-payment-count uint uint)

;; User invoice lists (for querying)
(define-map user-invoice-count principal uint)

;; Currency settings (for custom tokens)
(define-map currency-settings
    uint
    {
        name: (string-ascii 32),
        enabled: bool,
        token-contract: (optional principal)
    }
)

;; public functions
;;

;; Initialize default currencies
(define-public (initialize-currencies)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set currency-settings currency-stx {
            name: "STX",
            enabled: true,
            token-contract: none
        })
        (map-set currency-settings currency-usda {
            name: "USDA",
            enabled: true,
            token-contract: none
        })
        (ok true)
    )
)

;; Create a new invoice
(define-public (create-invoice (recipient principal) (amount uint) (currency uint) (due-date uint) (description (string-ascii 256)))
    (let
        (
            (invoice-id (var-get invoice-nonce))
            (current-time block-height)
        )
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (> due-date current-time) err-invalid-date)
        (asserts! (is-valid-currency currency) err-invalid-currency)

        (map-set invoices invoice-id {
            issuer: tx-sender,
            recipient: recipient,
            amount: amount,
            currency: currency,
            due-date: due-date,
            created-at: current-time,
            status: status-pending,
            description: description,
            late-fee-applied: false,
            paid-amount: u0,
            paid-at: none
        })

        ;; Increment invoice nonce
        (var-set invoice-nonce (+ invoice-id u1))

        ;; Track user invoice count
        (map-set user-invoice-count tx-sender
            (+ (default-to u0 (map-get? user-invoice-count tx-sender)) u1))

        (ok invoice-id)
    )
)

;; Pay an invoice
(define-public (pay-invoice (invoice-id uint) (amount uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
            (current-time block-height)
            (is-overdue (> current-time (get due-date invoice)))
            (total-amount (if (and is-overdue (not (get late-fee-applied invoice)))
                (calculate-amount-with-late-fee (get amount invoice))
                (get amount invoice)))
            (remaining-amount (- total-amount (get paid-amount invoice)))
            (payment-index (default-to u0 (map-get? invoice-payment-count invoice-id)))
            (platform-fee (calculate-platform-fee amount))
            (issuer-payment (- amount platform-fee))
        )
        ;; Validate payment
        (asserts! (not (is-eq (get status invoice) status-cancelled)) err-invoice-cancelled)
        (asserts! (not (is-eq (get status invoice) status-paid)) err-already-paid)
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (<= amount remaining-amount) err-invalid-amount)

        ;; Process payment based on currency (currently only STX supported)
        (asserts! (is-eq (get currency invoice) currency-stx) err-invalid-currency)

        ;; Transfer STX to issuer
        (try! (stx-transfer? issuer-payment tx-sender (get issuer invoice)))
        ;; Transfer platform fee
        (try! (stx-transfer? platform-fee tx-sender (var-get platform-fee-collector)))

        ;; Record payment
        (map-set payments { invoice-id: invoice-id, payment-index: payment-index } {
            payer: tx-sender,
            amount: amount,
            paid-at: current-time,
            currency: (get currency invoice)
        })

        ;; Update payment count
        (map-set invoice-payment-count invoice-id (+ payment-index u1))

        ;; Update invoice
        (let
            (
                (new-paid-amount (+ (get paid-amount invoice) amount))
                (is-fully-paid (is-eq new-paid-amount total-amount))
            )
            (map-set invoices invoice-id (merge invoice {
                paid-amount: new-paid-amount,
                status: (if is-fully-paid status-paid (if is-overdue status-overdue status-pending)),
                paid-at: (if is-fully-paid (some current-time) none),
                late-fee-applied: (if (and is-overdue (not (get late-fee-applied invoice))) true (get late-fee-applied invoice))
            }))
        )

        (ok true)
    )
)

;; Cancel an invoice (only issuer can cancel)
(define-public (cancel-invoice (invoice-id uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
        )
        (asserts! (is-eq tx-sender (get issuer invoice)) err-unauthorized)
        (asserts! (is-eq (get status invoice) status-pending) err-already-paid)

        (map-set invoices invoice-id (merge invoice {
            status: status-cancelled
        }))

        (ok true)
    )
)

;; Update invoice status based on due date (can be called by anyone to update overdue status)
(define-public (update-invoice-status (invoice-id uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
            (current-time block-height)
            (is-overdue (> current-time (get due-date invoice)))
        )
        (asserts! (is-eq (get status invoice) status-pending) err-already-paid)

        (if is-overdue
            (begin
                (map-set invoices invoice-id (merge invoice {
                    status: status-overdue
                }))
                (ok true)
            )
            (ok false)
        )
    )
)

;; Admin: Update platform fee
(define-public (set-platform-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-fee u1000) err-invalid-amount) ;; Max 10%
        (var-set platform-fee-percentage new-fee)
        (ok true)
    )
)

;; Admin: Update late fee
(define-public (set-late-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-fee u2000) err-invalid-amount) ;; Max 20%
        (var-set late-fee-percentage new-fee)
        (ok true)
    )
)

;; Admin: Update fee collector
(define-public (set-fee-collector (new-collector principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set platform-fee-collector new-collector)
        (ok true)
    )
)

;; Admin: Add or update currency
(define-public (set-currency (currency-id uint) (name (string-ascii 32)) (enabled bool) (token-contract (optional principal)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set currency-settings currency-id {
            name: name,
            enabled: enabled,
            token-contract: token-contract
        })
        (ok true)
    )
)

;; read only functions
;;

;; Get invoice details
(define-read-only (get-invoice (invoice-id uint))
    (ok (map-get? invoices invoice-id))
)

;; Get payment details
(define-read-only (get-payment (invoice-id uint) (payment-index uint))
    (ok (map-get? payments { invoice-id: invoice-id, payment-index: payment-index }))
)

;; Get invoice payment count
(define-read-only (get-payment-count (invoice-id uint))
    (ok (default-to u0 (map-get? invoice-payment-count invoice-id)))
)

;; Get user invoice count
(define-read-only (get-user-invoice-count (user principal))
    (ok (default-to u0 (map-get? user-invoice-count user)))
)

;; Get current invoice nonce
(define-read-only (get-invoice-nonce)
    (ok (var-get invoice-nonce))
)

;; Get platform fee percentage
(define-read-only (get-platform-fee-percentage)
    (ok (var-get platform-fee-percentage))
)

;; Get late fee percentage
(define-read-only (get-late-fee-percentage)
    (ok (var-get late-fee-percentage))
)

;; Get fee collector
(define-read-only (get-fee-collector)
    (ok (var-get platform-fee-collector))
)

;; Get currency settings
(define-read-only (get-currency-settings (currency-id uint))
    (ok (map-get? currency-settings currency-id))
)

;; Check if invoice is overdue
(define-read-only (is-invoice-overdue (invoice-id uint))
    (match (map-get? invoices invoice-id)
        invoice (ok (> block-height (get due-date invoice)))
        err-not-found
    )
)

;; Calculate total amount due (including late fees if applicable)
(define-read-only (get-total-amount-due (invoice-id uint))
    (match (map-get? invoices invoice-id)
        invoice
            (let
                (
                    (is-overdue (> block-height (get due-date invoice)))
                    (base-amount (get amount invoice))
                )
                (ok (if (and is-overdue (not (get late-fee-applied invoice)))
                    (calculate-amount-with-late-fee base-amount)
                    base-amount))
            )
        err-not-found
    )
)

;; Get remaining balance on invoice
(define-read-only (get-remaining-balance (invoice-id uint))
    (match (map-get? invoices invoice-id)
        invoice
            (let
                (
                    (total-due (unwrap-panic (get-total-amount-due invoice-id)))
                    (paid (get paid-amount invoice))
                )
                (ok (- total-due paid))
            )
        err-not-found
    )
)

;; private functions
;;

;; Calculate platform fee
(define-private (calculate-platform-fee (amount uint))
    (/ (* amount (var-get platform-fee-percentage)) u10000)
)

;; Calculate amount with late fee
(define-private (calculate-amount-with-late-fee (amount uint))
    (+ amount (/ (* amount (var-get late-fee-percentage)) u10000))
)

;; Validate currency
(define-private (is-valid-currency (currency-id uint))
    (match (map-get? currency-settings currency-id)
        settings (get enabled settings)
        false
    )
)
