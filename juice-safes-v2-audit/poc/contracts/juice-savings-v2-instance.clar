(use-trait gas-trait 'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.gas-station-trait.gas-station-trait)
(use-trait sip-010-trait 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE.sip-010-trait-ft-standard.sip-010-trait)
(use-trait sip-009-trait 'SP2PABAF9FTAJYNFZH93XENAJ8FVY99RRM50D2JG9.nft-trait.nft-trait)
(use-trait signer-manager-trait 'SP000000000000000000002Q6VF78.pox-5.signer-manager-trait)
(impl-trait 'SP28MP1HQDJWQAFSQJN2HBAXBVP7H7THD1W2NYZVK.pillar-wallet-trait.pillar-wallet-trait)
(define-constant err-unauthorised (err u4001))
(define-constant err-invalid-signature (err u4002))
(define-constant err-forbidden (err u4003))
(define-constant err-unregistered-pubkey (err u4004))
(define-constant err-not-admin-pubkey (err u4005))
(define-constant err-signature-replay (err u4006))
(define-constant err-inactive-required (err u4007))
(define-constant err-no-pending-recovery (err u4008))
(define-constant err-in-cooldown (err u4009))
(define-constant err-invalid-operation (err u4010))
(define-constant err-already-executed (err u4011))
(define-constant err-vetoed (err u4012))
(define-constant err-not-signaled (err u4013))
(define-constant err-cooldown-not-passed (err u4014))
(define-constant err-threshold-exceeded (err u4015))
(define-constant err-cooldown-too-long (err u4016))
(define-constant err-cooldown-too-short (err u4017))
(define-constant err-no-pending-transfer (err u4018))
(define-constant err-token-locked (err u4019))
(define-constant err-zero-amount (err u4020))
(define-constant err-memo-mismatch (err u4021))
(define-constant err-not-staking (err u4022))
(define-constant err-invalid-pool (err u4023))
(define-constant err-fee-token-not-allowed (err u4030))
(define-constant INACTIVITY-PERIOD u52560)
(define-constant MAX-GAS-CEILING u10000)
(define-constant MAX-STX-GAS-CEILING u1000000)
(define-constant MAX-USDCX-GAS-CEILING u1000000)
(define-constant MAX-CONFIG-COOLDOWN u4032)
(define-constant MIN-COOLDOWN u144)
(define-constant DEPLOYED-BURNT-BLOCK burn-block-height)
(define-constant SBTC-CONTRACT 'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token)
(define-constant USDCX-CONTRACT 'SP120SBRBQJ00MCWS7TM5R8WJNTTKD5K0HFRC2CNE.usdcx)
(define-constant FAKFUN-DEPLOYER 'SP28MP1HQDJWQAFSQJN2HBAXBVP7H7THD1W2NYZVK)
(define-constant RP-ID-HASH-JUICEOFBTC-COM 0x1516f9ea2a21f961d99143eedf2aeeab86e3784a34a401b038bb97a7631e668b)
(define-constant POX5 'SP000000000000000000002Q6VF78.pox-5)
(define-constant JUICE-SIGNER 'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-pool-sbtc-signer)
(define-constant JUICE-STX-SIGNER 'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-pool-stx-signer)
(define-constant FASTPOOL-SIGNER 'SPMPMA1V6P430M8C91QS1G9XJ95S59JS1TZFZ4Q4.fastpool-max500-signer-manager)
(define-read-only (is-allowed-pool (pool principal))
  (or
    (is-eq pool JUICE-SIGNER)
    (is-eq pool JUICE-STX-SIGNER)
    (is-eq pool FASTPOOL-SIGNER)
  )
)
(define-constant NUM-CYCLES u96)
(define-data-var keeper principal 'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22)
(define-data-var last-activity-block uint burn-block-height)
(define-data-var recovery-address principal 'SP000000000000000000002Q6VF78)
(define-data-var pubkey-initialized bool false)
(define-data-var owner principal 'SP000000000000000000002Q6VF78)
(define-data-var pending-recovery principal 'SP000000000000000000002Q6VF78)
(define-data-var pending-transfer principal 'SP000000000000000000002Q6VF78)
(define-fungible-token ect)
(define-map used-pubkey-authorizations
  (buff 32)
  (buff 33)
)
(define-map used-assertions
  (buff 32)
  bool
)
(define-data-var wallet-config {
  stx-threshold: uint,
  sbtc-threshold: uint,
  cooldown-period: uint,
  config-signaled-at: (optional uint),
} {
  stx-threshold: u100000000,
  sbtc-threshold: u100000,
  cooldown-period: u144,
  config-signaled-at: none,
})
(define-data-var max-gas-amount uint u1000)
(define-data-var max-stx-gas-amount uint u1000000)
(define-data-var max-usdcx-gas-amount uint u1000000)
(define-data-var token-lock-enabled bool false)
(define-data-var spent-this-period {
  stx: uint,
  sbtc: uint,
  gas: uint,
  gas-stx: uint,
  gas-usdcx: uint,
  period-start: uint,
} {
  stx: u0,
  sbtc: u0,
  gas: u0,
  gas-stx: u0,
  gas-usdcx: u0,
  period-start: DEPLOYED-BURNT-BLOCK,
})
(define-private (get-current-spent)
  (let (
      (spent (var-get spent-this-period))
      (config (var-get wallet-config))
      (period-expired (> burn-block-height
        (+ (get period-start spent) (get cooldown-period config))
      ))
    )
    (if period-expired
      {
        stx: u0,
        sbtc: u0,
        gas: u0,
        gas-stx: u0,
        gas-usdcx: u0,
        period-start: burn-block-height,
      }
      spent
    )
  )
)
(define-private (add-spent-stx (amount uint))
  (let ((current (get-current-spent)))
    (var-set spent-this-period
      (merge current { stx: (+ (get stx current) amount) })
    )
  )
)
(define-private (add-spent-sbtc (amount uint))
  (let ((current (get-current-spent)))
    (var-set spent-this-period
      (merge current { sbtc: (+ (get sbtc current) amount) })
    )
  )
)
(define-private (add-spent-gas (amount uint))
  (let ((current (get-current-spent)))
    (var-set spent-this-period
      (merge current { gas: (+ (get gas current) amount) })
    )
  )
)
(define-private (add-spent-stx-gas (amount uint))
  (let ((current (get-current-spent)))
    (var-set spent-this-period
      (merge current { gas-stx: (+ (get gas-stx current) amount) })
    )
  )
)
(define-private (add-spent-usdcx-gas (amount uint))
  (let ((current (get-current-spent)))
    (var-set spent-this-period
      (merge current { gas-usdcx: (+ (get gas-usdcx current) amount) })
    )
  )
)
(define-constant GAS-ENFORCED true)
(define-constant GAS-EXEMPT false)
(define-constant GAS-CALLS-PER-PERIOD u25)
(define-private (max-gas-per-period)
  (* (var-get max-gas-amount) GAS-CALLS-PER-PERIOD)
)
(define-private (max-stx-gas-per-period)
  (* (var-get max-stx-gas-amount) GAS-CALLS-PER-PERIOD)
)
(define-private (max-usdcx-gas-per-period)
  (* (var-get max-usdcx-gas-amount) GAS-CALLS-PER-PERIOD)
)
(define-private (pay-gas-accounted
    (g <gas-trait>)
    (enforce bool)
  )
  (let ((before (unwrap-panic (contract-call? 'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token
      get-balance current-contract
    ))))
    (try! (as-contract? ((with-ft SBTC-CONTRACT "sbtc-token" (var-get max-gas-amount)))
      (try! (contract-call? g pay-gas))
    ))
    (let (
        (after (unwrap-panic (contract-call? 'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token
          get-balance current-contract
        )))
        (fee (if (> before after)
          (- before after)
          u0
        ))
      )
      (asserts!
        (not (and
          enforce
          (> (+ (get gas (get-current-spent)) fee) (max-gas-per-period))
        ))
        err-threshold-exceeded
      )
      (add-spent-gas fee)
      (ok true)
    )
  )
)
(define-map pending-operations
  uint
  {
    op-type: (string-ascii 20),
    amount: uint,
    recipient: principal,
    token: (optional principal),
    extension: (optional principal),
    payload: (optional (buff 2048)),
    execute-after: uint,
    executed: bool,
    vetoed: bool,
    passkey-created: bool,
  }
)
(define-data-var operation-nonce uint u0)
(define-data-var pending-max-gas {
  amount: uint,
  proposed-at: uint,
} {
  amount: u0,
  proposed-at: u0,
})
(define-data-var pending-max-stx-gas {
  amount: uint,
  proposed-at: uint,
} {
  amount: u0,
  proposed-at: u0,
})
(define-data-var pending-max-usdcx-gas {
  amount: uint,
  proposed-at: uint,
} {
  amount: u0,
  proposed-at: u0,
})
(define-data-var pending-config {
  stx-threshold: uint,
  sbtc-threshold: uint,
  cooldown-period: uint,
} {
  stx-threshold: u0,
  sbtc-threshold: u0,
  cooldown-period: u0,
})
(define-read-only (get-pending-config)
  (var-get pending-config)
)
(define-read-only (get-pending-max-gas)
  (var-get pending-max-gas)
)
(define-public (propose-max-gas-amount (amount uint))
  (begin
    (try! (is-admin-calling tx-sender))
    (asserts! (<= amount MAX-GAS-CEILING) err-threshold-exceeded)
    (var-set pending-max-gas {
      amount: amount,
      proposed-at: burn-block-height,
    })
    (update-activity)
    (print {
      event: "propose-max-gas-amount",
      amount: amount,
    })
    (ok true)
  )
)
(define-public (confirm-max-gas-amount
    (sig-auth {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    })
    (gas (optional <gas-trait>))
  )
  (let (
      (pending (var-get pending-max-gas))
      (config (var-get wallet-config))
      (wallet-cooldown (get cooldown-period config))
      (effective (if (> wallet-cooldown MAX-CONFIG-COOLDOWN)
        MAX-CONFIG-COOLDOWN
        wallet-cooldown
      ))
    )
    (try! (is-authorized (some {
      message-hash: (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.smart-wallet-standard-auth-helpers-v10
        build-confirm-max-gas-amount-hash {
        auth-id: (get auth-id sig-auth),
        amount: (get amount pending),
      }),
      pubkey: (get pubkey sig-auth),
      signature: (get signature sig-auth),
      authenticator-data: (get authenticator-data sig-auth),
      client-data-prefix: (get client-data-prefix sig-auth),
      client-data-suffix: (get client-data-suffix sig-auth),
    })))
    (match gas
      g (try! (pay-gas-accounted g GAS-ENFORCED))
      true
    )
    (asserts! (not (is-eq (get proposed-at pending) u0)) err-not-signaled)
    (asserts! (>= burn-block-height (+ (get proposed-at pending) effective))
      err-in-cooldown
    )
    (var-set max-gas-amount (get amount pending))
    (var-set pending-max-gas {
      amount: u0,
      proposed-at: u0,
    })
    (update-activity)
    (print {
      event: "confirm-max-gas-amount",
      amount: (get amount pending),
    })
    (ok true)
  )
)
(define-read-only (get-max-gas-amount)
  (var-get max-gas-amount)
)
(define-read-only (get-max-stx-gas-amount)
  (var-get max-stx-gas-amount)
)
(define-read-only (get-pending-max-stx-gas)
  (var-get pending-max-stx-gas)
)
(define-public (propose-max-stx-gas-amount (amount uint))
  (begin
    (try! (is-admin-calling tx-sender))
    (asserts! (<= amount MAX-STX-GAS-CEILING) err-threshold-exceeded)
    (var-set pending-max-stx-gas {
      amount: amount,
      proposed-at: burn-block-height,
    })
    (update-activity)
    (print {
      event: "propose-max-stx-gas-amount",
      amount: amount,
    })
    (ok true)
  )
)
(define-public (confirm-max-stx-gas-amount
    (sig-auth {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    })
    (gas (optional <gas-trait>))
  )
  (let (
      (pending (var-get pending-max-stx-gas))
      (config (var-get wallet-config))
      (wallet-cooldown (get cooldown-period config))
      (effective (if (> wallet-cooldown MAX-CONFIG-COOLDOWN)
        MAX-CONFIG-COOLDOWN
        wallet-cooldown
      ))
    )
    (try! (is-authorized (some {
      message-hash: (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-safe-auth-helpers-v4
        build-confirm-max-stx-gas-amount-hash {
        auth-id: (get auth-id sig-auth),
        amount: (get amount pending),
      }),
      pubkey: (get pubkey sig-auth),
      signature: (get signature sig-auth),
      authenticator-data: (get authenticator-data sig-auth),
      client-data-prefix: (get client-data-prefix sig-auth),
      client-data-suffix: (get client-data-suffix sig-auth),
    })))
    (match gas
      g (try! (pay-gas-accounted g GAS-ENFORCED))
      true
    )
    (asserts! (not (is-eq (get proposed-at pending) u0)) err-not-signaled)
    (asserts! (>= burn-block-height (+ (get proposed-at pending) effective))
      err-in-cooldown
    )
    (var-set max-stx-gas-amount (get amount pending))
    (var-set pending-max-stx-gas {
      amount: u0,
      proposed-at: u0,
    })
    (update-activity)
    (print {
      event: "confirm-max-stx-gas-amount",
      amount: (get amount pending),
    })
    (ok true)
  )
)
(define-read-only (get-max-usdcx-gas-amount)
  (var-get max-usdcx-gas-amount)
)
(define-read-only (get-pending-max-usdcx-gas)
  (var-get pending-max-usdcx-gas)
)
(define-public (propose-max-usdcx-gas-amount (amount uint))
  (begin
    (try! (is-admin-calling tx-sender))
    (asserts! (<= amount MAX-USDCX-GAS-CEILING) err-threshold-exceeded)
    (var-set pending-max-usdcx-gas {
      amount: amount,
      proposed-at: burn-block-height,
    })
    (update-activity)
    (print {
      event: "propose-max-usdcx-gas-amount",
      amount: amount,
    })
    (ok true)
  )
)
(define-public (confirm-max-usdcx-gas-amount
    (sig-auth {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    })
    (gas (optional <gas-trait>))
  )
  (let (
      (pending (var-get pending-max-usdcx-gas))
      (config (var-get wallet-config))
      (wallet-cooldown (get cooldown-period config))
      (effective (if (> wallet-cooldown MAX-CONFIG-COOLDOWN)
        MAX-CONFIG-COOLDOWN
        wallet-cooldown
      ))
    )
    (try! (is-authorized (some {
      message-hash: (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-safe-auth-helpers-v4
        build-confirm-max-usdcx-gas-amount-hash {
        auth-id: (get auth-id sig-auth),
        amount: (get amount pending),
      }),
      pubkey: (get pubkey sig-auth),
      signature: (get signature sig-auth),
      authenticator-data: (get authenticator-data sig-auth),
      client-data-prefix: (get client-data-prefix sig-auth),
      client-data-suffix: (get client-data-suffix sig-auth),
    })))
    (match gas
      g (try! (pay-gas-accounted g GAS-ENFORCED))
      true
    )
    (asserts! (not (is-eq (get proposed-at pending) u0)) err-not-signaled)
    (asserts! (>= burn-block-height (+ (get proposed-at pending) effective))
      err-in-cooldown
    )
    (var-set max-usdcx-gas-amount (get amount pending))
    (var-set pending-max-usdcx-gas {
      amount: u0,
      proposed-at: u0,
    })
    (update-activity)
    (print {
      event: "confirm-max-usdcx-gas-amount",
      amount: (get amount pending),
    })
    (ok true)
  )
)
(define-read-only (get-token-lock-enabled)
  (var-get token-lock-enabled)
)
(define-public (toggle-token-lock
    (enabled bool)
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
  )
  (begin
    (asserts! (not (is-eq (var-get owner) 'SP000000000000000000002Q6VF78))
      err-unauthorised
    )
    (if enabled
      (match sig-auth
        sig-auth-details (begin
          (try! (is-authorized (some {
            message-hash: (contract-call?
              'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.smart-wallet-standard-auth-helpers-v7
              build-toggle-token-lock-hash {
              auth-id: (get auth-id sig-auth-details),
              enabled: enabled,
            }),
            pubkey: (get pubkey sig-auth-details),
            signature: (get signature sig-auth-details),
            authenticator-data: (get authenticator-data sig-auth-details),
            client-data-prefix: (get client-data-prefix sig-auth-details),
            client-data-suffix: (get client-data-suffix sig-auth-details),
          })))
          (match gas
            g (try! (pay-gas-accounted g GAS-ENFORCED))
            true
          )
        )
        (try! (is-authorized none))
      )
      (try! (is-admin-calling tx-sender))
    )
    (var-set token-lock-enabled enabled)
    (update-activity)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-token-lock-toggled enabled
    ))
    (ok true)
  )
)
(define-public (signal-config-change
    (new-stx-threshold uint)
    (new-sbtc-threshold uint)
    (new-cooldown-period uint)
  )
  (let ((config (var-get wallet-config)))
    (try! (is-authorized none))
    (asserts! (>= new-cooldown-period MIN-COOLDOWN) err-cooldown-too-short)
    (asserts! (<= new-cooldown-period MAX-CONFIG-COOLDOWN) err-cooldown-too-long)
    (var-set pending-config {
      stx-threshold: new-stx-threshold,
      sbtc-threshold: new-sbtc-threshold,
      cooldown-period: new-cooldown-period,
    })
    (var-set wallet-config
      (merge config { config-signaled-at: (some burn-block-height) })
    )
    (update-activity)
    (print {
      event: "signal-config-change",
      stx-threshold: new-stx-threshold,
      sbtc-threshold: new-sbtc-threshold,
      cooldown-period: new-cooldown-period,
      signaled-at: burn-block-height,
    })
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-signal-config-change
    ))
    (ok true)
  )
)
(define-public (set-wallet-config
    (sig-auth {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    })
    (gas (optional <gas-trait>))
  )
  (let (
      (config (var-get wallet-config))
      (pending (var-get pending-config))
      (new-stx-threshold (get stx-threshold pending))
      (new-sbtc-threshold (get sbtc-threshold pending))
      (new-cooldown-period (get cooldown-period pending))
      (signaled-at (default-to u0 (get config-signaled-at config)))
      (wallet-cooldown (get cooldown-period config))
      (effective-config-cooldown (if (> wallet-cooldown MAX-CONFIG-COOLDOWN)
        MAX-CONFIG-COOLDOWN
        wallet-cooldown
      ))
    )
    (try! (is-authorized (some {
      message-hash: (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.smart-wallet-standard-auth-helpers-v10
        build-set-wallet-config-hash {
        auth-id: (get auth-id sig-auth),
        stx-threshold: new-stx-threshold,
        sbtc-threshold: new-sbtc-threshold,
        cooldown-period: new-cooldown-period,
      }),
      pubkey: (get pubkey sig-auth),
      signature: (get signature sig-auth),
      authenticator-data: (get authenticator-data sig-auth),
      client-data-prefix: (get client-data-prefix sig-auth),
      client-data-suffix: (get client-data-suffix sig-auth),
    })))
    (match gas
      g (try! (pay-gas-accounted g GAS-ENFORCED))
      true
    )
    (asserts! (not (is-eq signaled-at u0)) err-not-signaled)
    (asserts! (>= burn-block-height (+ signaled-at effective-config-cooldown))
      err-in-cooldown
    )
    (var-set wallet-config {
      stx-threshold: new-stx-threshold,
      sbtc-threshold: new-sbtc-threshold,
      cooldown-period: new-cooldown-period,
      config-signaled-at: none,
    })
    (var-set pending-config {
      stx-threshold: u0,
      sbtc-threshold: u0,
      cooldown-period: u0,
    })
    (update-activity)
    (print {
      event: "set-wallet-config",
      stx-threshold: new-stx-threshold,
      sbtc-threshold: new-sbtc-threshold,
      cooldown-period: new-cooldown-period,
    })
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-wallet-config-set new-stx-threshold new-sbtc-threshold u0
      new-cooldown-period
    ))
    (ok true)
  )
)
(define-private (create-pending-operation
    (op-type (string-ascii 20))
    (amount uint)
    (recipient principal)
    (token (optional principal))
    (extension (optional principal))
    (payload (optional (buff 2048)))
    (passkey-created bool)
  )
  (let (
      (config (var-get wallet-config))
      (op-id (var-get operation-nonce))
    )
    (map-set pending-operations op-id {
      op-type: op-type,
      amount: amount,
      recipient: recipient,
      token: token,
      extension: extension,
      payload: payload,
      execute-after: (+ burn-block-height (get cooldown-period config)),
      executed: false,
      vetoed: false,
      passkey-created: passkey-created,
    })
    (var-set operation-nonce (+ op-id u1))
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-pending-operation op-id op-type amount recipient token extension
      payload (+ burn-block-height (get cooldown-period config))
    ))
    (ok op-id)
  )
)
(define-public (veto-operation
    (op-id uint)
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
  )
  (let ((op (unwrap! (map-get? pending-operations op-id) err-invalid-operation)))
    (match sig-auth
      sig-auth-details (begin
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.smart-wallet-standard-auth-helpers-v7
            build-veto-operation-hash {
            auth-id: (get auth-id sig-auth-details),
            op-id: op-id,
          }),
          pubkey: (get pubkey sig-auth-details),
          signature: (get signature sig-auth-details),
          authenticator-data: (get authenticator-data sig-auth-details),
          client-data-prefix: (get client-data-prefix sig-auth-details),
          client-data-suffix: (get client-data-suffix sig-auth-details),
        })))
        (match gas
          g (try! (pay-gas-accounted g GAS-ENFORCED))
          true
        )
      )
      (try! (is-authorized none))
    )
    (asserts! (not (get executed op)) err-already-executed)
    (map-set pending-operations op-id (merge op { vetoed: true }))
    (update-activity)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-operation-vetoed op-id
    ))
    (ok true)
  )
)
(define-read-only (get-pending-operation (op-id uint))
  (map-get? pending-operations op-id)
)
(define-private (would-exceed-stx-threshold (amount uint))
  (let (
      (config (var-get wallet-config))
      (spent (get-current-spent))
    )
    (> (+ (get stx spent) amount) (get stx-threshold config))
  )
)
(define-private (would-exceed-sbtc-threshold (amount uint))
  (let (
      (config (var-get wallet-config))
      (spent (get-current-spent))
    )
    (> (+ (get sbtc spent) amount) (get sbtc-threshold config))
  )
)
(define-private (is-authorized (sig-message-auth (optional {
  message-hash: (buff 32),
  pubkey: (buff 33),
  signature: (buff 64),
  authenticator-data: (buff 256),
  client-data-prefix: (buff 128),
  client-data-suffix: (buff 512),
})))
  (match sig-message-auth
    sig-message-details (consume-signature (get message-hash sig-message-details)
      (get pubkey sig-message-details) (get signature sig-message-details)
      (get authenticator-data sig-message-details)
      (get client-data-prefix sig-message-details)
      (get client-data-suffix sig-message-details)
    )
    (is-admin-calling tx-sender)
  )
)
(define-read-only (is-admin-calling (caller principal))
  (ok (asserts! (is-some (map-get? admins caller)) err-unauthorised))
)
(define-public (stx-transfer
    (amount uint)
    (recipient principal)
    (memo (optional (buff 34)))
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
  )
  (begin
    (update-activity)
    (match sig-auth
      sig-auth-details (begin
        (asserts! (not (var-get token-lock-enabled)) err-token-locked)
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.smart-wallet-standard-auth-helpers-v7
            build-stx-transfer-hash {
            auth-id: (get auth-id sig-auth-details),
            amount: amount,
            recipient: recipient,
            memo: memo,
          }),
          pubkey: (get pubkey sig-auth-details),
          signature: (get signature sig-auth-details),
          authenticator-data: (get authenticator-data sig-auth-details),
          client-data-prefix: (get client-data-prefix sig-auth-details),
          client-data-suffix: (get client-data-suffix sig-auth-details),
        })))
        (match gas
          g (try! (pay-gas-accounted g GAS-ENFORCED))
          true
        )
      )
      (try! (is-authorized none))
    )
    (if (would-exceed-stx-threshold amount)
      (begin
        (unwrap-panic (create-pending-operation "stx-transfer" amount recipient none none
          (some (unwrap-panic (to-consensus-buff? memo))) (is-some sig-auth)
        ))
        (ok true)
      )
      (begin
        (add-spent-stx amount)
        (try! (contract-call?
          'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
          log-stx-transfer amount recipient memo
        ))
        (as-contract? ((with-stx amount))
          (match memo
            to-print (try! (stx-transfer-memo? amount tx-sender recipient to-print))
            (try! (stx-transfer? amount tx-sender recipient))
          ))
      )
    )
  )
)
(define-public (execute-pending-stx-transfer
    (op-id uint)
    (memo (optional (buff 34)))
  )
  (let ((op (unwrap! (map-get? pending-operations op-id) err-invalid-operation)))
    (asserts! (is-eq (get op-type op) "stx-transfer") err-invalid-operation)
    (asserts! (not (get executed op)) err-already-executed)
    (asserts! (not (get vetoed op)) err-vetoed)
    (asserts! (>= burn-block-height (get execute-after op))
      err-cooldown-not-passed
    )
    (try! (is-authorized none))
    (update-activity)
    (map-set pending-operations op-id (merge op { executed: true }))
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-stx-transfer (get amount op) (get recipient op) memo
    ))
    (as-contract? ((with-stx (get amount op)))
      (match memo
        to-print (try! (stx-transfer-memo? (get amount op) tx-sender (get recipient op) to-print))
        (try! (stx-transfer? (get amount op) tx-sender (get recipient op)))
      ))
  )
)
(define-public (execute-pending-stx-transfer-now
    (op-id uint)
    (memo (optional (buff 34)))
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
  )
  (let ((op (unwrap! (map-get? pending-operations op-id) err-invalid-operation)))
    (asserts! (is-eq (get op-type op) "stx-transfer") err-invalid-operation)
    (asserts! (not (get executed op)) err-already-executed)
    (asserts! (not (get vetoed op)) err-vetoed)
    (asserts! (is-eq (get payload op) (to-consensus-buff? memo))
      err-memo-mismatch
    )
    (asserts! (not (var-get token-lock-enabled)) err-token-locked)
    (if (get passkey-created op)
      (try! (is-admin-calling tx-sender))
      (let ((sa (unwrap! sig-auth err-unauthorised)))
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.mm-safe-auth-helpers-v1
            build-execute-now-hash {
            auth-id: (get auth-id sa),
            op-id: op-id,
          }),
          pubkey: (get pubkey sa),
          signature: (get signature sa),
          authenticator-data: (get authenticator-data sa),
          client-data-prefix: (get client-data-prefix sa),
          client-data-suffix: (get client-data-suffix sa),
        })))
        (match gas
          g (try! (pay-gas-accounted g GAS-ENFORCED))
          true
        )
      )
    )
    (map-set pending-operations op-id (merge op { executed: true }))
    (update-activity)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-stx-transfer (get amount op) (get recipient op) memo
    ))
    (as-contract? ((with-stx (get amount op)))
      (match memo
        to-print (try! (stx-transfer-memo? (get amount op) tx-sender (get recipient op) to-print))
        (try! (stx-transfer? (get amount op) tx-sender (get recipient op)))
      ))
  )
)
(define-public (sip010-transfer
    (amount uint)
    (recipient principal)
    (memo (optional (buff 34)))
    (sip010 <sip-010-trait>)
    (token-name (string-ascii 128))
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
  )
  (begin
    (update-activity)
    (match sig-auth
      sig-auth-details (begin
        (asserts! (not (var-get token-lock-enabled)) err-token-locked)
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.smart-wallet-standard-auth-helpers-v7
            build-sip010-transfer-hash {
            auth-id: (get auth-id sig-auth-details),
            amount: amount,
            recipient: recipient,
            memo: memo,
            sip010: (contract-of sip010),
          }),
          pubkey: (get pubkey sig-auth-details),
          signature: (get signature sig-auth-details),
          authenticator-data: (get authenticator-data sig-auth-details),
          client-data-prefix: (get client-data-prefix sig-auth-details),
          client-data-suffix: (get client-data-suffix sig-auth-details),
        })))
        (match gas
          g (try! (pay-gas-accounted g GAS-ENFORCED))
          true
        )
      )
      (try! (is-authorized none))
    )
    (if (and (is-eq (contract-of sip010) SBTC-CONTRACT) (would-exceed-sbtc-threshold amount))
      (begin
        (unwrap-panic (create-pending-operation "sbtc-transfer" amount recipient
          (some SBTC-CONTRACT) none
          (some (unwrap-panic (to-consensus-buff? memo))) (is-some sig-auth)
        ))
        (ok true)
      )
      (begin
        (if (is-eq (contract-of sip010) SBTC-CONTRACT)
          (add-spent-sbtc amount)
          true
        )
        (try! (contract-call?
          'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
          log-sip010-transfer (contract-of sip010) amount recipient memo
        ))
        (as-contract? ((with-ft (contract-of sip010) token-name amount))
          (try! (contract-call? sip010 transfer amount current-contract recipient memo))
        )
      )
    )
  )
)
(define-private (paid-fee-recipient)
  (default-to tx-sender tx-sponsor?)
)
(define-public (stx-transfer-with-fee
    (amount uint)
    (recipient principal)
    (memo (optional (buff 34)))
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (fee uint)
  )
  (let ((fee-to (paid-fee-recipient)))
    (update-activity)
    (match sig-auth
      sa (begin
        (asserts! (not (var-get token-lock-enabled)) err-token-locked)
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-safe-auth-helpers-v4
            build-stx-transfer-paid-hash {
            auth-id: (get auth-id sa),
            amount: amount,
            recipient: recipient,
            memo: memo,
            fee: fee,
            fee-to: fee-to,
          }),
          pubkey: (get pubkey sa),
          signature: (get signature sa),
          authenticator-data: (get authenticator-data sa),
          client-data-prefix: (get client-data-prefix sa),
          client-data-suffix: (get client-data-suffix sa),
        })))
      )
      (try! (is-authorized none))
    )
    (if (> fee u0)
      (begin
        (asserts! (<= fee (var-get max-stx-gas-amount)) err-threshold-exceeded)
        (asserts!
          (<= (+ (get gas-stx (get-current-spent)) fee) (max-stx-gas-per-period))
          err-threshold-exceeded
        )
        (add-spent-stx-gas fee)
        (try! (as-contract? ((with-stx fee))
          (try! (stx-transfer? fee tx-sender fee-to))
        ))
      )
      true
    )
    (if (would-exceed-stx-threshold amount)
      (begin
        (unwrap-panic (create-pending-operation "stx-transfer" amount recipient none none
          (some (unwrap-panic (to-consensus-buff? memo))) (is-some sig-auth)
        ))
        (ok true)
      )
      (begin
        (add-spent-stx amount)
        (try! (contract-call?
          'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
          log-stx-transfer amount recipient memo
        ))
        (as-contract? ((with-stx amount))
          (match memo
            to-print (try! (stx-transfer-memo? amount tx-sender recipient to-print))
            (try! (stx-transfer? amount tx-sender recipient))
          ))
      )
    )
  )
)
(define-public (sip010-transfer-with-fee
    (amount uint)
    (recipient principal)
    (memo (optional (buff 34)))
    (sip010 <sip-010-trait>)
    (token-name (string-ascii 128))
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (fee uint)
  )
  (let (
      (fee-to (paid-fee-recipient))
      (is-sbtc (is-eq (contract-of sip010) SBTC-CONTRACT))
      (is-usdcx (is-eq (contract-of sip010) USDCX-CONTRACT))
    )
    (asserts! (or is-sbtc is-usdcx) err-fee-token-not-allowed)
    (update-activity)
    (match sig-auth
      sa (begin
        (asserts! (not (var-get token-lock-enabled)) err-token-locked)
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-safe-auth-helpers-v4
            build-sip010-transfer-paid-hash {
            auth-id: (get auth-id sa),
            amount: amount,
            recipient: recipient,
            memo: memo,
            sip010: (contract-of sip010),
            fee: fee,
            fee-to: fee-to,
          }),
          pubkey: (get pubkey sa),
          signature: (get signature sa),
          authenticator-data: (get authenticator-data sa),
          client-data-prefix: (get client-data-prefix sa),
          client-data-suffix: (get client-data-suffix sa),
        })))
      )
      (try! (is-authorized none))
    )
    (if (> fee u0)
      (begin
        (if is-sbtc
          (begin
            (asserts! (<= fee (var-get max-gas-amount)) err-threshold-exceeded)
            (asserts!
              (<= (+ (get gas (get-current-spent)) fee) (max-gas-per-period))
              err-threshold-exceeded
            )
            (add-spent-gas fee)
          )
          (begin
            (asserts! (<= fee (var-get max-usdcx-gas-amount))
              err-threshold-exceeded
            )
            (asserts!
              (<= (+ (get gas-usdcx (get-current-spent)) fee)
                (max-usdcx-gas-per-period)
              )
              err-threshold-exceeded
            )
            (add-spent-usdcx-gas fee)
          )
        )
        (try! (as-contract? ((with-ft (contract-of sip010) token-name fee))
          (try! (contract-call? sip010 transfer fee current-contract fee-to none))
        ))
      )
      true
    )
    (if (and is-sbtc (would-exceed-sbtc-threshold amount))
      (begin
        (unwrap-panic (create-pending-operation "sbtc-transfer" amount recipient
          (some SBTC-CONTRACT) none
          (some (unwrap-panic (to-consensus-buff? memo))) (is-some sig-auth)
        ))
        (ok true)
      )
      (begin
        (if is-sbtc
          (add-spent-sbtc amount)
          true
        )
        (try! (contract-call?
          'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
          log-sip010-transfer (contract-of sip010) amount recipient memo
        ))
        (as-contract? ((with-ft (contract-of sip010) token-name amount))
          (try! (contract-call? sip010 transfer amount current-contract recipient memo))
        )
      )
    )
  )
)
(define-public (execute-pending-sbtc-transfer
    (op-id uint)
    (memo (optional (buff 34)))
  )
  (let ((op (unwrap! (map-get? pending-operations op-id) err-invalid-operation)))
    (asserts! (is-eq (get op-type op) "sbtc-transfer") err-invalid-operation)
    (asserts! (not (get executed op)) err-already-executed)
    (asserts! (not (get vetoed op)) err-vetoed)
    (asserts! (>= burn-block-height (get execute-after op))
      err-cooldown-not-passed
    )
    (try! (is-authorized none))
    (update-activity)
    (map-set pending-operations op-id (merge op { executed: true }))
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-sip010-transfer SBTC-CONTRACT (get amount op) (get recipient op)
      memo
    ))
    (as-contract? ((with-ft SBTC-CONTRACT "sbtc-token" (get amount op)))
      (try! (contract-call? 'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token
        transfer (get amount op) current-contract (get recipient op) memo
      ))
    )
  )
)
(define-public (execute-pending-sbtc-transfer-now
    (op-id uint)
    (memo (optional (buff 34)))
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
  )
  (let ((op (unwrap! (map-get? pending-operations op-id) err-invalid-operation)))
    (asserts! (is-eq (get op-type op) "sbtc-transfer") err-invalid-operation)
    (asserts! (not (get executed op)) err-already-executed)
    (asserts! (not (get vetoed op)) err-vetoed)
    (asserts! (is-eq (get payload op) (to-consensus-buff? memo))
      err-memo-mismatch
    )
    (asserts! (not (var-get token-lock-enabled)) err-token-locked)
    (if (get passkey-created op)
      (try! (is-admin-calling tx-sender))
      (let ((sa (unwrap! sig-auth err-unauthorised)))
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.mm-safe-auth-helpers-v1
            build-execute-now-hash {
            auth-id: (get auth-id sa),
            op-id: op-id,
          }),
          pubkey: (get pubkey sa),
          signature: (get signature sa),
          authenticator-data: (get authenticator-data sa),
          client-data-prefix: (get client-data-prefix sa),
          client-data-suffix: (get client-data-suffix sa),
        })))
        (match gas
          g (try! (pay-gas-accounted g GAS-ENFORCED))
          true
        )
      )
    )
    (map-set pending-operations op-id (merge op { executed: true }))
    (update-activity)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-sip010-transfer SBTC-CONTRACT (get amount op) (get recipient op)
      memo
    ))
    (as-contract? ((with-ft SBTC-CONTRACT "sbtc-token" (get amount op)))
      (try! (contract-call? 'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token
        transfer (get amount op) current-contract (get recipient op) memo
      ))
    )
  )
)
(define-public (sbtc-initiate-withdrawal
    (amount uint)
    (recipient {
      version: (buff 1),
      hashbytes: (buff 32),
    })
    (max-fee uint)
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
  )
  (begin
    (update-activity)
    (match sig-auth
      sig-auth-details (begin
        (asserts! (not (var-get token-lock-enabled)) err-token-locked)
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.smart-wallet-standard-auth-helpers-v8
            build-sbtc-withdrawal-hash {
            auth-id: (get auth-id sig-auth-details),
            amount: amount,
            recipient: recipient,
            max-fee: max-fee,
          }),
          pubkey: (get pubkey sig-auth-details),
          signature: (get signature sig-auth-details),
          authenticator-data: (get authenticator-data sig-auth-details),
          client-data-prefix: (get client-data-prefix sig-auth-details),
          client-data-suffix: (get client-data-suffix sig-auth-details),
        })))
        (match gas
          g (try! (pay-gas-accounted g GAS-ENFORCED))
          true
        )
      )
      (try! (is-authorized none))
    )
    (if (would-exceed-sbtc-threshold (+ amount max-fee))
      (begin
        (unwrap-panic (create-pending-operation "sbtc-withdraw" amount current-contract
          (some SBTC-CONTRACT) none
          (some (unwrap-panic (to-consensus-buff? {
            recipient: recipient,
            max-fee: max-fee,
          })))
          (is-some sig-auth)
        ))
        (ok true)
      )
      (begin
        (add-spent-sbtc (+ amount max-fee))
        (try! (as-contract? ((with-ft SBTC-CONTRACT "sbtc-token" (+ amount max-fee)))
          (try! (contract-call?
            'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-withdrawal
            initiate-withdrawal-request amount recipient max-fee
          ))
        ))
        (ok true)
      )
    )
  )
)
(define-public (execute-pending-sbtc-withdrawal (op-id uint))
  (let ((op (unwrap! (map-get? pending-operations op-id) err-invalid-operation)))
    (asserts! (is-eq (get op-type op) "sbtc-withdraw") err-invalid-operation)
    (asserts! (not (get executed op)) err-already-executed)
    (asserts! (not (get vetoed op)) err-vetoed)
    (asserts! (>= burn-block-height (get execute-after op))
      err-cooldown-not-passed
    )
    (try! (is-authorized none))
    (update-activity)
    (let (
        (raw (unwrap! (get payload op) err-invalid-operation))
        (parsed (unwrap!
          (from-consensus-buff? {
            recipient: {
              version: (buff 1),
              hashbytes: (buff 32),
            },
            max-fee: uint,
          }
            raw
          )
          err-invalid-operation
        ))
        (the-recipient (get recipient parsed))
        (the-max-fee (get max-fee parsed))
        (the-amount (get amount op))
        (lock-total (+ the-amount the-max-fee))
      )
      (map-set pending-operations op-id (merge op { executed: true }))
      (as-contract? ((with-ft SBTC-CONTRACT "sbtc-token" lock-total))
        (try! (contract-call?
          'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-withdrawal
          initiate-withdrawal-request the-amount the-recipient the-max-fee
        ))
      )
    )
  )
)
(define-public (execute-pending-sbtc-withdrawal-now
    (op-id uint)
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
  )
  (let ((op (unwrap! (map-get? pending-operations op-id) err-invalid-operation)))
    (asserts! (is-eq (get op-type op) "sbtc-withdraw") err-invalid-operation)
    (asserts! (not (get executed op)) err-already-executed)
    (asserts! (not (get vetoed op)) err-vetoed)
    (asserts! (not (var-get token-lock-enabled)) err-token-locked)
    (if (get passkey-created op)
      (try! (is-admin-calling tx-sender))
      (let ((sa (unwrap! sig-auth err-unauthorised)))
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.mm-safe-auth-helpers-v1
            build-execute-now-hash {
            auth-id: (get auth-id sa),
            op-id: op-id,
          }),
          pubkey: (get pubkey sa),
          signature: (get signature sa),
          authenticator-data: (get authenticator-data sa),
          client-data-prefix: (get client-data-prefix sa),
          client-data-suffix: (get client-data-suffix sa),
        })))
        (match gas
          g (try! (pay-gas-accounted g GAS-ENFORCED))
          true
        )
      )
    )
    (let (
        (raw (unwrap! (get payload op) err-invalid-operation))
        (parsed (unwrap!
          (from-consensus-buff? {
            recipient: {
              version: (buff 1),
              hashbytes: (buff 32),
            },
            max-fee: uint,
          }
            raw
          )
          err-invalid-operation
        ))
        (the-recipient (get recipient parsed))
        (the-max-fee (get max-fee parsed))
        (the-amount (get amount op))
        (lock-total (+ the-amount the-max-fee))
      )
      (map-set pending-operations op-id (merge op { executed: true }))
      (update-activity)
      (as-contract? ((with-ft SBTC-CONTRACT "sbtc-token" lock-total))
        (try! (contract-call?
          'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-withdrawal
          initiate-withdrawal-request the-amount the-recipient the-max-fee
        ))
      )
    )
  )
)
(define-private (authorize-now-paid
    (op-id uint)
    (passkey-created bool)
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (fee uint)
  )
  (if passkey-created
    (is-admin-calling tx-sender)
    (let ((sa (unwrap! sig-auth err-unauthorised)))
      (is-authorized (some {
        message-hash: (contract-call?
          'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-safe-auth-helpers-v4
          build-execute-now-paid-hash {
          auth-id: (get auth-id sa),
          op-id: op-id,
          fee: fee,
          fee-to: (paid-fee-recipient),
        }),
        pubkey: (get pubkey sa),
        signature: (get signature sa),
        authenticator-data: (get authenticator-data sa),
        client-data-prefix: (get client-data-prefix sa),
        client-data-suffix: (get client-data-suffix sa),
      }))
    )
  )
)
(define-private (pay-stx-fee (fee uint))
  (let ((fee-to (paid-fee-recipient)))
    (if (> fee u0)
      (begin
        (asserts! (<= fee (var-get max-stx-gas-amount)) err-threshold-exceeded)
        (asserts!
          (<= (+ (get gas-stx (get-current-spent)) fee) (max-stx-gas-per-period))
          err-threshold-exceeded
        )
        (add-spent-stx-gas fee)
        (as-contract? ((with-stx fee))
          (try! (stx-transfer? fee tx-sender fee-to))
        )
      )
      (ok true)
    )
  )
)
(define-public (execute-pending-stx-transfer-now-with-fee
    (op-id uint)
    (memo (optional (buff 34)))
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (fee uint)
  )
  (let ((op (unwrap! (map-get? pending-operations op-id) err-invalid-operation)))
    (asserts! (is-eq (get op-type op) "stx-transfer") err-invalid-operation)
    (asserts! (not (get executed op)) err-already-executed)
    (asserts! (not (get vetoed op)) err-vetoed)
    (asserts! (is-eq (get payload op) (to-consensus-buff? memo))
      err-memo-mismatch
    )
    (asserts! (not (var-get token-lock-enabled)) err-token-locked)
    (try! (authorize-now-paid op-id (get passkey-created op) sig-auth fee))
    (try! (pay-stx-fee fee))
    (map-set pending-operations op-id (merge op { executed: true }))
    (update-activity)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-stx-transfer (get amount op) (get recipient op) memo
    ))
    (as-contract? ((with-stx (get amount op)))
      (match memo
        to-print (try! (stx-transfer-memo? (get amount op) tx-sender (get recipient op) to-print))
        (try! (stx-transfer? (get amount op) tx-sender (get recipient op)))
      ))
  )
)
(define-public (sip009-transfer
    (nft-id uint)
    (recipient principal)
    (sip009 <sip-009-trait>)
    (token-name (string-ascii 128))
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
  )
  (begin
    (update-activity)
    (match sig-auth
      sig-auth-details (begin
        (asserts! (not (var-get token-lock-enabled)) err-token-locked)
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.smart-wallet-standard-auth-helpers-v7
            build-sip009-transfer-hash {
            auth-id: (get auth-id sig-auth-details),
            nft-id: nft-id,
            recipient: recipient,
            sip009: (contract-of sip009),
          }),
          pubkey: (get pubkey sig-auth-details),
          signature: (get signature sig-auth-details),
          authenticator-data: (get authenticator-data sig-auth-details),
          client-data-prefix: (get client-data-prefix sig-auth-details),
          client-data-suffix: (get client-data-suffix sig-auth-details),
        })))
        (match gas
          g (try! (pay-gas-accounted g GAS-ENFORCED))
          true
        )
      )
      (try! (is-authorized none))
    )
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-sip009-transfer nft-id recipient (contract-of sip009)
    ))
    (as-contract? ((with-nft (contract-of sip009) token-name (list nft-id)))
      (try! (contract-call? sip009 transfer nft-id current-contract recipient))
    )
  )
)
(define-map admins
  principal
  bool
)
(define-map pubkey-to-admin
  (buff 33)
  principal
)
(define-read-only (is-admin-pubkey (pubkey (buff 33)))
  (let ((user-opt (map-get? pubkey-to-admin pubkey)))
    (match user-opt
      user (ok (unwrap! (is-admin-calling user) err-not-admin-pubkey))
      err-unregistered-pubkey
    )
  )
)
(define-public (propose-transfer-wallet (new-admin principal))
  (begin
    (try! (is-admin-calling tx-sender))
    (asserts! (not (is-eq new-admin tx-sender)) err-forbidden)
    (var-set pending-transfer new-admin)
    (update-activity)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-propose-transfer-wallet new-admin
    ))
    (ok true)
  )
)
(define-public (confirm-transfer-wallet
    (sig-auth {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    })
    (gas (optional <gas-trait>))
  )
  (let ((pending (var-get pending-transfer)))
    (asserts! (not (is-eq pending 'SP000000000000000000002Q6VF78))
      err-no-pending-transfer
    )
    (try! (is-authorized (some {
      message-hash: (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.smart-wallet-standard-auth-helpers-v7
        build-confirm-transfer-hash {
        auth-id: (get auth-id sig-auth),
        new-admin: pending,
      }),
      pubkey: (get pubkey sig-auth),
      signature: (get signature sig-auth),
      authenticator-data: (get authenticator-data sig-auth),
      client-data-prefix: (get client-data-prefix sig-auth),
      client-data-suffix: (get client-data-suffix sig-auth),
    })))
    (match gas
      g (try! (pay-gas-accounted g GAS-EXEMPT))
      true
    )
    (try! (ft-mint? ect u1 current-contract))
    (try! (ft-burn? ect u1 current-contract))
    (asserts! (not (is-eq pending current-contract)) err-unauthorised)
    (asserts! (not (is-eq pending (var-get owner))) err-unauthorised)
    (map-set admins pending true)
    (map-delete admins (var-get owner))
    (var-set owner pending)
    (var-set keeper pending)
    (var-set pending-transfer 'SP000000000000000000002Q6VF78)
    (update-activity)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-wallet-transferred pending
    ))
    (ok true)
  )
)
(define-read-only (verify-signature
    (message-hash (buff 32))
    (pubkey (buff 33))
    (signature (buff 64))
    (authenticator-data (buff 256))
    (client-data-prefix (buff 128))
    (client-data-suffix (buff 512))
  )
  (let ((auth-rp-id (unwrap!
      (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.clarity-5-webauthn-v4
        get-rp-id-hash authenticator-data
      )
      err-invalid-signature
    )))
    (try! (is-admin-pubkey pubkey))
    (asserts! (is-eq auth-rp-id RP-ID-HASH-JUICEOFBTC-COM) err-invalid-signature)
    (asserts!
      (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.clarity-5-webauthn-v4
        is-user-verified authenticator-data
      )
      err-invalid-signature
    )
    (ok (asserts!
      (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.clarity-5-webauthn-v4
        verify-webauthn-signature pubkey message-hash authenticator-data
        client-data-prefix client-data-suffix signature
      )
      err-invalid-signature
    ))
  )
)
(define-private (consume-signature
    (message-hash (buff 32))
    (pubkey (buff 33))
    (signature (buff 64))
    (authenticator-data (buff 256))
    (client-data-prefix (buff 128))
    (client-data-suffix (buff 512))
  )
  (let ((assertion-id (sha256 (concat authenticator-data signature))))
    (try! (verify-signature message-hash pubkey signature authenticator-data
      client-data-prefix client-data-suffix
    ))
    (asserts! (is-none (map-get? used-pubkey-authorizations message-hash))
      err-signature-replay
    )
    (asserts! (is-none (map-get? used-assertions assertion-id))
      err-signature-replay
    )
    (map-set used-pubkey-authorizations message-hash pubkey)
    (map-set used-assertions assertion-id true)
    (ok true)
  )
)
(define-read-only (get-owner)
  (ok (var-get owner))
)
(define-read-only (is-inactive)
  (> burn-block-height (+ INACTIVITY-PERIOD (var-get last-activity-block)))
)
(define-private (update-activity)
  (var-set last-activity-block burn-block-height)
)
(define-public (propose-recovery
    (new-recovery principal)
    (sig-auth {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    })
    (gas (optional <gas-trait>))
  )
  (begin
    (try! (is-authorized (some {
      message-hash: (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.smart-wallet-standard-auth-helpers-v7
        build-propose-recovery-hash {
        auth-id: (get auth-id sig-auth),
        new-recovery: new-recovery,
      }),
      pubkey: (get pubkey sig-auth),
      signature: (get signature sig-auth),
      authenticator-data: (get authenticator-data sig-auth),
      client-data-prefix: (get client-data-prefix sig-auth),
      client-data-suffix: (get client-data-suffix sig-auth),
    })))
    (match gas
      g (try! (pay-gas-accounted g GAS-ENFORCED))
      true
    )
    (asserts! (not (is-eq new-recovery current-contract)) err-unauthorised)
    (var-set pending-recovery new-recovery)
    (update-activity)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-propose-recovery new-recovery
    ))
    (ok true)
  )
)
(define-public (confirm-recovery)
  (let ((pending (var-get pending-recovery)))
    (asserts! (not (is-eq pending 'SP000000000000000000002Q6VF78))
      err-no-pending-recovery
    )
    (try! (is-admin-calling tx-sender))
    (var-set recovery-address pending)
    (var-set pending-recovery 'SP000000000000000000002Q6VF78)
    (update-activity)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-confirm-recovery pending
    ))
    (ok true)
  )
)
(define-public (recover-inactive-wallet (new-admin principal))
  (begin
    (asserts! (is-inactive) err-inactive-required)
    (asserts! (is-eq tx-sender (var-get recovery-address)) err-unauthorised)
    (map-delete admins (var-get owner))
    (asserts! (not (is-eq new-admin current-contract)) err-unauthorised)
    (map-set admins new-admin true)
    (var-set owner new-admin)
    (var-set keeper new-admin)
    (var-set last-activity-block burn-block-height)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-recover-inactive-wallet new-admin tx-sender
    ))
    (ok true)
  )
)
(define-read-only (locked-ustx)
  (get locked (stx-account current-contract))
)
(define-public (stake-stx-juice
    (signer <signer-manager-trait>)
    (amount-ustx uint)
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
    (signer-calldata (optional (buff 500)))
  )
  (begin
    (update-activity)
    (match sig-auth
      sig-auth-details (begin
        (asserts! (not (var-get token-lock-enabled)) err-token-locked)
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-safe-auth-helpers-v3
            build-stake-stx-juice-pool-hash {
            auth-id: (get auth-id sig-auth-details),
            amount-ustx: amount-ustx,
            pool: (contract-of signer),
            signer-calldata: signer-calldata,
          }),
          pubkey: (get pubkey sig-auth-details),
          signature: (get signature sig-auth-details),
          authenticator-data: (get authenticator-data sig-auth-details),
          client-data-prefix: (get client-data-prefix sig-auth-details),
          client-data-suffix: (get client-data-suffix sig-auth-details),
        })))
        (match gas
          g (try! (pay-gas-accounted g GAS-ENFORCED))
          true
        )
      )
      (try! (is-authorized none))
    )
    (asserts! (> amount-ustx u0) err-zero-amount)
    (asserts! (is-allowed-pool (contract-of signer)) err-invalid-pool)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-stake-stx amount-ustx
    ))
    (try! (as-contract? ((with-staking amount-ustx))
      (try! (contract-call? POX5 stake signer amount-ustx NUM-CYCLES burn-block-height
        signer-calldata
      ))
    ))
    (print {
      event: "stake-stx-juice",
      pool: (contract-of signer),
      amount-ustx: amount-ustx,
      num-cycles: NUM-CYCLES,
      signer-calldata: signer-calldata,
    })
    (ok true)
  )
)
(define-public (update-stake-stx-juice
    (signer <signer-manager-trait>)
    (old-signer <signer-manager-trait>)
    (amount-increase uint)
    (cycles-to-extend uint)
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
    (signer-calldata (optional (buff 500)))
  )
  (begin
    (update-activity)
    (match sig-auth
      sig-auth-details (begin
        (asserts! (not (var-get token-lock-enabled)) err-token-locked)
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-safe-auth-helpers-v3
            build-update-stake-stx-juice-pool-hash {
            auth-id: (get auth-id sig-auth-details),
            amount-increase: amount-increase,
            cycles-to-extend: cycles-to-extend,
            pool: (contract-of signer),
            signer-calldata: signer-calldata,
          }),
          pubkey: (get pubkey sig-auth-details),
          signature: (get signature sig-auth-details),
          authenticator-data: (get authenticator-data sig-auth-details),
          client-data-prefix: (get client-data-prefix sig-auth-details),
          client-data-suffix: (get client-data-suffix sig-auth-details),
        })))
        (match gas
          g (try! (pay-gas-accounted g GAS-ENFORCED))
          true
        )
      )
      (try! (is-authorized none))
    )
    (asserts!
      (or
        (> amount-increase u0)
        (> cycles-to-extend u0)
        (not (is-eq (contract-of signer) (contract-of old-signer)))
      )
      err-zero-amount
    )
    (asserts! (is-allowed-pool (contract-of signer)) err-invalid-pool)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-stake-stx amount-increase
    ))
    (try! (as-contract? ((with-staking (+ (locked-ustx) amount-increase)))
      (try! (contract-call? POX5 stake-update signer old-signer cycles-to-extend
        amount-increase signer-calldata
      ))
    ))
    (print {
      event: "update-stake-stx-juice",
      pool: (contract-of signer),
      amount-increase: amount-increase,
      cycles-to-extend: cycles-to-extend,
      signer-calldata: signer-calldata,
    })
    (ok true)
  )
)
(define-public (unstake
    (old-signer <signer-manager-trait>)
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
  )
  (begin
    (update-activity)
    (match sig-auth
      sig-auth-details (begin
        (asserts! (not (var-get token-lock-enabled)) err-token-locked)
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-safe-auth-helpers-v1
            build-unstake-stx-juice-hash { auth-id: (get auth-id sig-auth-details) }
          ),
          pubkey: (get pubkey sig-auth-details),
          signature: (get signature sig-auth-details),
          authenticator-data: (get authenticator-data sig-auth-details),
          client-data-prefix: (get client-data-prefix sig-auth-details),
          client-data-suffix: (get client-data-suffix sig-auth-details),
        })))
        (match gas
          g (try! (pay-gas-accounted g GAS-ENFORCED))
          true
        )
      )
      (try! (is-authorized none))
    )
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-revoke-fast-pool
    ))
    (try! (as-contract? ((with-pox)) (try! (contract-call? POX5 unstake old-signer))))
    (print { event: "unstake" })
    (ok true)
  )
)
(define-read-only (get-keeper)
  (var-get keeper)
)
(define-public (set-keeper
    (new-keeper principal)
    (sig-auth (optional {
      auth-id: uint,
      pubkey: (buff 33),
      signature: (buff 64),
      authenticator-data: (buff 256),
      client-data-prefix: (buff 128),
      client-data-suffix: (buff 512),
    }))
    (gas (optional <gas-trait>))
  )
  (begin
    (update-activity)
    (match sig-auth
      sig-auth-details (begin
        (asserts! (not (var-get token-lock-enabled)) err-token-locked)
        (try! (is-authorized (some {
          message-hash: (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-autostake-safe-auth-helpers-v1
            build-set-keeper-hash {
            auth-id: (get auth-id sig-auth-details),
            keeper: new-keeper,
          }),
          pubkey: (get pubkey sig-auth-details),
          signature: (get signature sig-auth-details),
          authenticator-data: (get authenticator-data sig-auth-details),
          client-data-prefix: (get client-data-prefix sig-auth-details),
          client-data-suffix: (get client-data-suffix sig-auth-details),
        })))
        (match gas
          g (try! (pay-gas-accounted g GAS-ENFORCED))
          true
        )
      )
      (try! (is-authorized none))
    )
    (print {
      event: "set-keeper",
      old: (var-get keeper),
      new: new-keeper,
    })
    (var-set keeper new-keeper)
    (ok true)
  )
)
(define-public (restake)
  (let (
      (amount (get unlocked (stx-account current-contract)))
      (info (unwrap! (contract-call? POX5 get-staker-info current-contract)
        err-not-staking
      ))
      (current-cycle (contract-call? POX5 current-pox-reward-cycle))
      (unlock-cycle (+ (get first-reward-cycle info) (get num-cycles info)))
      (target-unlock-cycle (+ current-cycle u1 NUM-CYCLES))
      (cycles-to-extend (if (> target-unlock-cycle unlock-cycle)
        (- target-unlock-cycle unlock-cycle)
        u0
      ))
    )
    (asserts! (is-eq contract-caller (var-get keeper)) err-unauthorised)
    (asserts! (is-eq (get signer info) JUICE-SIGNER) err-invalid-pool)
    (asserts! (> unlock-cycle (+ current-cycle u1)) err-not-staking)
    (asserts! (or (> amount u0) (> cycles-to-extend u0)) err-zero-amount)
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-stake-stx amount
    ))
    (try! (as-contract? ((with-staking (+ (locked-ustx) amount)))
      (try! (contract-call? POX5 stake-update JUICE-SIGNER JUICE-SIGNER
        cycles-to-extend amount none
      ))
    ))
    (print {
      event: "restake",
      keeper: contract-caller,
      amount: amount,
      cycles-to-extend: cycles-to-extend,
    })
    (ok {
      amount: amount,
      cycles-to-extend: cycles-to-extend,
    })
  )
)
(map-set admins 'SP000000000000000000002Q6VF78 true)
(define-public (onboard
    (pubkey (buff 33))
    (new-owner principal)
    (recovery-wallet (optional principal))
    (stx-threshold uint)
    (sbtc-threshold uint)
    (cooldown-period uint)
  )
  (let ((recovery (default-to 'SP000000000000000000002Q6VF78 recovery-wallet)))
    (asserts! (is-eq tx-sender FAKFUN-DEPLOYER) err-unauthorised)
    (asserts! (not (var-get pubkey-initialized)) err-unauthorised)
    (map-set pubkey-to-admin pubkey new-owner)
    (map-delete admins 'SP000000000000000000002Q6VF78)
    (asserts! (not (is-eq new-owner current-contract)) err-unauthorised)
    (map-set admins new-owner true)
    (var-set owner new-owner)
    (asserts! (not (is-eq recovery current-contract)) err-unauthorised)
    (asserts! (not (is-eq recovery new-owner)) err-unauthorised)
    (asserts! (>= cooldown-period MIN-COOLDOWN) err-cooldown-too-short)
    (asserts! (<= cooldown-period MAX-CONFIG-COOLDOWN) err-cooldown-too-long)
    (var-set recovery-address recovery)
    (var-set wallet-config {
      stx-threshold: stx-threshold,
      sbtc-threshold: sbtc-threshold,
      cooldown-period: cooldown-period,
      config-signaled-at: none,
    })
    (var-set pubkey-initialized true)
    (update-activity)
    (try! (as-contract? ()
      (try! (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
        register-wallet
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-savings-v2
      ))
    ))
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-admin-added new-owner
    ))
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-confirm-recovery recovery
    ))
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-wallet-config-set stx-threshold sbtc-threshold u0 cooldown-period
    ))
    (try! (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.fakfun-wallet-core-v2
      log-wallet-initialized pubkey
    ))
    (ok true)
  )
)

