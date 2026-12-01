# Phase 7: DynamoDB and S3 Storage Layer

## What did I build?

The diagnosis Lambda now stores the original telemetry JSON in S3 and writes a compact diagnosis record plus its S3 object key into a single DynamoDB table. Terraform provisions the table, time-based global index, and a separate least-privilege role for the diagnosis Lambda.

## Why use two storage services?

Think of DynamoDB as the library's catalog card and S3 as the box holding the full evidence. The catalog is fast to search by device or recent incident; the original payload stays in a separate object.

## Jargon translation

- **Single-table design:** One DynamoDB table stores related record types using key prefixes to distinguish them.
- **Partition key (`PK`):** The label DynamoDB uses to group related items; here it groups incidents for one device.
- **Sort key (`SK`):** The label that orders items within a group; here timestamps put a device's incidents in time order.
- **Global secondary index (GSI):** An extra lookup path with a different grouping; here it supports recent incidents across all devices.
- **Least privilege:** Each function gets only the permissions its job requires.
- **On-demand billing:** DynamoDB adjusts capacity to requests, which avoids choosing fixed read/write capacity for this small workload.

## STAR interview story

- **Situation:** NetWatch could diagnose a network snapshot but had no durable history or way to retrieve the original evidence.
- **Task:** Add storage that supports per-device history and a global recent-incidents view without putting large raw payloads into every query record.
- **Action and Result:** I used an on-demand DynamoDB table with device/time keys and a global time index, stored each original payload in S3, and restricted write permissions to the diagnosis Lambda; incident metadata can now point back to its raw evidence.

## Important limitation

The S3 upload and DynamoDB write are separate actions, not one all-or-nothing transaction. If S3 succeeds and DynamoDB fails, an unreferenced S3 object can remain. The two Lambdas also remain independently invoked until a later phase connects them.
