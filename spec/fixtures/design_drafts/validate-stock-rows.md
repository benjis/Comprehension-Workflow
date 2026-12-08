# Validate stock receipt rows

- Slice ID `validate-stock-rows`
- Design Version `v1.0`

## Purpose

Check parsed stock receipt rows before an import. The caller can preview the rows eligible for import and explain why other rows were skipped. Separate receipt rows may refer to the same SKU, the identifier for a product.

## New Concepts & Responsibilities

**Proposed design skeleton**

### RESPONSIBILITY-001 · Validate the batch

`validate_stock_rows(rows: list of receipt rows, catalog_skus: set of text) -> StockValidation` calls `check_stock_row` for each row and collects the results. It uses only the supplied values and returns a snapshot. See `BLOCK-001`.

### RESPONSIBILITY-002 · Check one row

`check_stock_row(row: receipt row, catalog_skus: set of text) -> row check` reports whether the SKU is recognized and whether the quantity is a positive integer. The batch keeps the two checks independent. This function reads its inputs and returns the check. See `BLOCK-002`.

## Data Structures

### DATA-STRUCTURE-001 · Row and row check

A receipt row carries `line_number` (positive integer), `sku` (text), and `quantity` (raw text). The row check is a temporary record containing `sku_recognized` (boolean) and `units` (positive integer or null when the quantity is invalid). The batch uses the source row and these two values to assemble `StockValidation`.

### DATA-STRUCTURE-002 · StockValidation

An immutable record returned to the caller. The caller reads each field by name.

| Field | Type | Meaning | Example |
| --- | --- | --- | --- |
| `accepted_stock_rows` | List of records with `line_number` (positive integer), `sku` (text), and `units` (positive integer) | Rows with both a recognized SKU and a valid quantity, in input order. | Line 2, `MUG-1`, 4 units |
| `recognized_skus` | Set of text | Catalog SKUs seen anywhere in the input. A row can contribute its SKU even when its quantity fails. | `MUG-1`, `CUP-4` |
| `row_errors` | List of records with `line_number` (positive integer), `field` (`sku` or `quantity`), and `message` (text) | One entry per failed check, in input order with SKU errors first within a row. | Line 3, `quantity`, “Enter a positive whole number” |

In this example, line 3 contains `CUP-4` and `0`. The recognized set includes `CUP-4` while the accepted list contains only line 2. Empty lists or sets mean there were no entries for that field.

## Design Rationale <!-- cw:design-rationale -->

### RATIONALE-001 · Name the three results at the boundary

A positional triple is compact but makes the caller remember which collection sits at each position and what it guarantees. A named record gives each collection its own contract. The extra field names are shared by the validator and the preview. Use the project's ordinary record representation.

## Structured Behavioral Pseudocode <!-- cw:structured-pseudocode -->

```text
Stock import
  validate_stock_rows(rows: list of receipt rows, catalog_skus: set of text) -> StockValidation
    BLOCK-001 | Collect accepted rows and explain failures | Rationale RATIONALE-001
    Start with empty collections.
    FOR EACH row in input order
      Get sku_recognized and units from check_stock_row.
      IF sku_recognized is true
        Add the SKU to recognized_skus.
      ELSE
        Add a sku error to row_errors for this line.
      IF units is null
        Add a quantity error to row_errors for this line.
      IF sku_recognized is true and units is present
        Add a record with line_number, sku, and units to accepted_stock_rows.
    RETURN the immutable StockValidation record.
```

```text
Stock import
  check_stock_row(row: receipt row, catalog_skus: set of text) -> row check
    BLOCK-002 | Check the product and quantity independently | Rationale —
    Set sku_recognized according to whether the SKU appears in catalog_skus.
    Read the quantity as whole units. Use null if it does not represent a positive integer.
    RETURN the row check with sku_recognized and units.
```

## Critical Invariants

- An accepted row contributes its SKU to `recognized_skus`.
- Validation reads the supplied rows and catalog. Import writes are outside this operation.
