package com.example.flutter_application_1.capture

/**
 * What leaves the device for one transaction: normalized values only. Deliberately absent: the app's
 * package name, the notification key, the bank reference and its hash, merchant-free debug data and
 * any notification text. The server derives the owner from the signed-in session.
 */
object SyncPayload {
    val KEYS = setOf(
        "op_id", "tx_id", "revision", "direction", "kind", "amount_minor", "currency", "merchant",
        "occurred_on", "pocket_id", "related_tx_id", "category", "origin", "status",
    )

    fun of(op: SyncOp): Map<String, Any?> = mapOf(
        "op_id" to op.opId,
        "tx_id" to op.txId,
        "revision" to op.revision,
        "direction" to op.tx.direction.name,
        "kind" to op.tx.kind.name,
        "amount_minor" to op.tx.amountMinor,
        "currency" to op.tx.currency,
        "merchant" to op.tx.merchant,
        "occurred_on" to op.tx.occurredOn,
        "pocket_id" to op.tx.pocketId,
        "related_tx_id" to op.tx.relatedTxId,
        "category" to op.tx.category,
        "origin" to op.tx.origin,
        "status" to op.tx.status,
    )
}
