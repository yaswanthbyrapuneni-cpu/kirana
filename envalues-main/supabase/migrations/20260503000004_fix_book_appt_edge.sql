-- Fix book appointment node: always→end edge must be a fallback,
-- not a non-fallback at priority=1 which fires before the 'Main Menu' edge (priority=2).

UPDATE flow_edges
SET
  is_fallback = true,
  priority    = 99
WHERE
  source_node_id IN (
    'b2b60001-0001-0000-0000-000000000004',  -- book appt (owner 1)
    'b2b60002-0001-0000-0000-000000000004'   -- book appt (owner 2)
  )
  AND condition_type = 'always'
  AND is_fallback = false;
