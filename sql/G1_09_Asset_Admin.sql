-- =============================================================
-- STARS - Script 09: Asset administration (manager adds, edits and deletes devices)
-- 1 package (pkg_asset_admin), 1 trigger (trg_asset_change_audit)
-- Run AFTER script 07. It adds NO rows by itself.
-- Devices are managed from the app: Manager -> Assets.
-- Safe to run again (CREATE OR REPLACE).
-- =============================================================

-- -------------------------------------------------------------
-- P5: pkg_asset_admin
-- Business rules:
--   R27  Asset tag and serial number are required and must be unique (also uq_asset_tag, uq_asset_serial)
--   R28  Warranty cannot end before the purchase date, and cost cannot be negative (also ck_asset_warranty, ck_asset_cost)
--   R29  Status "Assigned" is set only by handing a device out (pkg_asset.assign_asset).
--        An assigned device must be returned before its status can change.
--   R30  A device with any history (loans or tickets) cannot be deleted. Set it to Retired instead.
-- Dates come in as text 'YYYY-MM-DD', so the web page and Oracle agree on the day.
-- -------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_asset_admin AS
  -- Adds a device as 'In Stock'. Returns the new asset_id.
  FUNCTION add_asset (
    p_type_name      IN asset_type.type_name%TYPE,
    p_vendor_name    IN vendor.vendor_name%TYPE,
    p_asset_tag      IN asset.asset_tag%TYPE,
    p_serial_no      IN asset.serial_no%TYPE,
    p_model          IN asset.model%TYPE,
    p_purchase_date  IN VARCHAR2,
    p_purchase_cost  IN asset.purchase_cost%TYPE,
    p_warranty_end   IN VARCHAR2
  ) RETURN asset.asset_id%TYPE;

  -- Changes a device's details and status.
  PROCEDURE update_asset (
    p_asset_id       IN asset.asset_id%TYPE,
    p_type_name      IN asset_type.type_name%TYPE,
    p_vendor_name    IN vendor.vendor_name%TYPE,
    p_asset_tag      IN asset.asset_tag%TYPE,
    p_serial_no      IN asset.serial_no%TYPE,
    p_model          IN asset.model%TYPE,
    p_purchase_date  IN VARCHAR2,
    p_purchase_cost  IN asset.purchase_cost%TYPE,
    p_warranty_end   IN VARCHAR2,
    p_status         IN asset.asset_status%TYPE
  );

  -- Deletes a device that has no history (R30).
  PROCEDURE delete_asset (
    p_asset_id IN asset.asset_id%TYPE
  );
END pkg_asset_admin;
/

CREATE OR REPLACE PACKAGE BODY pkg_asset_admin AS

  -- Turns 'YYYY-MM-DD' into a DATE. Empty text gives NULL.
  FUNCTION to_day (p_text IN VARCHAR2) RETURN DATE
  IS
  BEGIN
    IF TRIM(p_text) IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN TO_DATE(p_text, 'YYYY-MM-DD');
  EXCEPTION
    WHEN OTHERS THEN
      RAISE_APPLICATION_ERROR(-20414, 'Date "' || p_text || '" is not a valid date. Use YYYY-MM-DD.');
  END to_day;

  -- The checks that add_asset and update_asset share (R27, R28).
  -- p_asset_id is NULL for a new device.
  PROCEDURE check_details (
    p_asset_id       IN  asset.asset_id%TYPE,
    p_type_name      IN  VARCHAR2,
    p_vendor_name    IN  VARCHAR2,
    p_asset_tag      IN  VARCHAR2,
    p_serial_no      IN  VARCHAR2,
    p_purchase_date  IN  DATE,
    p_purchase_cost  IN  NUMBER,
    p_warranty_end   IN  DATE,
    o_type_id        OUT asset_type.asset_type_id%TYPE,
    o_vendor_id      OUT vendor.vendor_id%TYPE
  )
  IS
    v_count NUMBER;
  BEGIN
    IF TRIM(p_asset_tag) IS NULL OR TRIM(p_serial_no) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20411, 'Asset tag and serial number are required.');
    END IF;

    SELECT COUNT(*) INTO v_count FROM asset
    WHERE  UPPER(asset_tag) = UPPER(TRIM(p_asset_tag)) AND asset_id <> NVL(p_asset_id, -1);
    IF v_count > 0 THEN
      RAISE_APPLICATION_ERROR(-20412, 'Asset tag ' || UPPER(TRIM(p_asset_tag)) || ' is already used by another device.');
    END IF;

    SELECT COUNT(*) INTO v_count FROM asset
    WHERE  UPPER(serial_no) = UPPER(TRIM(p_serial_no)) AND asset_id <> NVL(p_asset_id, -1);
    IF v_count > 0 THEN
      RAISE_APPLICATION_ERROR(-20412, 'Serial number ' || TRIM(p_serial_no) || ' is already used by another device.');
    END IF;

    BEGIN
      SELECT asset_type_id INTO o_type_id FROM asset_type WHERE type_name = p_type_name;
      SELECT vendor_id     INTO o_vendor_id FROM vendor   WHERE vendor_name = p_vendor_name;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20413, 'Device type "' || p_type_name || '" or vendor "' || p_vendor_name || '" not found.');
    END;

    IF p_purchase_cost < 0 THEN
      RAISE_APPLICATION_ERROR(-20414, 'Purchase cost cannot be negative.');
    END IF;
    IF p_warranty_end < p_purchase_date THEN
      RAISE_APPLICATION_ERROR(-20414, 'Warranty cannot end before the purchase date.');
    END IF;
  END check_details;


  FUNCTION add_asset (
    p_type_name      IN asset_type.type_name%TYPE,
    p_vendor_name    IN vendor.vendor_name%TYPE,
    p_asset_tag      IN asset.asset_tag%TYPE,
    p_serial_no      IN asset.serial_no%TYPE,
    p_model          IN asset.model%TYPE,
    p_purchase_date  IN VARCHAR2,
    p_purchase_cost  IN asset.purchase_cost%TYPE,
    p_warranty_end   IN VARCHAR2
  ) RETURN asset.asset_id%TYPE
  IS
    v_type_id   asset_type.asset_type_id%TYPE;
    v_vendor_id vendor.vendor_id%TYPE;
    v_bought    DATE := to_day(p_purchase_date);
    v_warranty  DATE := to_day(p_warranty_end);
    v_asset_id  asset.asset_id%TYPE;
  BEGIN
    check_details(NULL, p_type_name, p_vendor_name, p_asset_tag, p_serial_no,
                  v_bought, p_purchase_cost, v_warranty, v_type_id, v_vendor_id);

    INSERT INTO asset (asset_id, asset_type_id, vendor_id, asset_tag, serial_no, model,
                       purchase_date, purchase_cost, warranty_end_date, asset_status)
    VALUES (seq_asset.NEXTVAL, v_type_id, v_vendor_id, UPPER(TRIM(p_asset_tag)), TRIM(p_serial_no), TRIM(p_model),
            v_bought, p_purchase_cost, v_warranty, 'In Stock')
    RETURNING asset_id INTO v_asset_id;

    COMMIT;
    RETURN v_asset_id;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END add_asset;


  PROCEDURE update_asset (
    p_asset_id       IN asset.asset_id%TYPE,
    p_type_name      IN asset_type.type_name%TYPE,
    p_vendor_name    IN vendor.vendor_name%TYPE,
    p_asset_tag      IN asset.asset_tag%TYPE,
    p_serial_no      IN asset.serial_no%TYPE,
    p_model          IN asset.model%TYPE,
    p_purchase_date  IN VARCHAR2,
    p_purchase_cost  IN asset.purchase_cost%TYPE,
    p_warranty_end   IN VARCHAR2,
    p_status         IN asset.asset_status%TYPE
  )
  IS
    v_old_status asset.asset_status%TYPE;
    v_type_id    asset_type.asset_type_id%TYPE;
    v_vendor_id  vendor.vendor_id%TYPE;
    v_bought     DATE := to_day(p_purchase_date);
    v_warranty   DATE := to_day(p_warranty_end);
  BEGIN
    BEGIN
      SELECT asset_status INTO v_old_status FROM asset WHERE asset_id = p_asset_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20415, 'Asset ' || p_asset_id || ' not found.');
    END;

    check_details(p_asset_id, p_type_name, p_vendor_name, p_asset_tag, p_serial_no,
                  v_bought, p_purchase_cost, v_warranty, v_type_id, v_vendor_id);

    -- R29: "Assigned" comes only from handing the device out
    IF p_status = 'Assigned' AND v_old_status <> 'Assigned' THEN
      RAISE_APPLICATION_ERROR(-20416, 'To assign asset ' || p_asset_id || ', hand it out to an employee instead.');
    END IF;
    IF v_old_status = 'Assigned' AND p_status <> 'Assigned' THEN
      RAISE_APPLICATION_ERROR(-20416, 'Asset ' || p_asset_id || ' is assigned. Return it to stock before changing its status.');
    END IF;

    UPDATE asset   -- trg_asset_audit logs a status change
    SET    asset_type_id     = v_type_id,
           vendor_id         = v_vendor_id,
           asset_tag         = UPPER(TRIM(p_asset_tag)),
           serial_no         = TRIM(p_serial_no),
           model             = TRIM(p_model),
           purchase_date     = v_bought,
           purchase_cost     = p_purchase_cost,
           warranty_end_date = v_warranty,
           asset_status      = p_status    -- ck_asset_status checks the value
    WHERE  asset_id = p_asset_id;

    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END update_asset;


  PROCEDURE delete_asset (
    p_asset_id IN asset.asset_id%TYPE
  )
  IS
    v_loans   NUMBER;
    v_tickets NUMBER;
    v_count   NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_count FROM asset WHERE asset_id = p_asset_id;
    IF v_count = 0 THEN
      RAISE_APPLICATION_ERROR(-20415, 'Asset ' || p_asset_id || ' not found.');
    END IF;

    SELECT COUNT(*) INTO v_loans   FROM asset_assignment WHERE asset_id = p_asset_id;
    SELECT COUNT(*) INTO v_tickets FROM ticket           WHERE asset_id = p_asset_id;

    -- R30: keep devices that appear in any history
    IF v_loans + v_tickets > 0 THEN
      RAISE_APPLICATION_ERROR(-20417, 'Asset ' || p_asset_id || ' has history (' || v_loans || ' loan(s), ' ||
        v_tickets || ' ticket(s)). Set its status to Retired instead.');
    END IF;

    DELETE FROM asset WHERE asset_id = p_asset_id;
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END delete_asset;

END pkg_asset_admin;
/

-- -------------------------------------------------------------
-- T8: audit trail when a device is added or deleted
-- (status changes are already logged by trg_asset_audit in script 04)
-- -------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_asset_change_audit
AFTER INSERT OR DELETE ON asset
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    INSERT INTO audit_log (audit_id, table_name, action, record_id, changed_by, changed_at, details)
    VALUES (seq_audit.NEXTVAL, 'ASSET', 'INSERT', :NEW.asset_id, USER, SYSTIMESTAMP,
            'New device: ' || :NEW.asset_tag || ' ' || :NEW.model);
  ELSE
    INSERT INTO audit_log (audit_id, table_name, action, record_id, changed_by, changed_at, details)
    VALUES (seq_audit.NEXTVAL, 'ASSET', 'DELETE', :OLD.asset_id, USER, SYSTIMESTAMP,
            'Deleted device: ' || :OLD.asset_tag || ' ' || :OLD.model);
  END IF;
END;
/

-- Quick check: both objects should be VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('PKG_ASSET_ADMIN', 'TRG_ASSET_CHANGE_AUDIT')
ORDER BY object_name, object_type;

-- -------------------------------------------------------------
-- Demo tests. These CHANGE rows, so they are commented out. The app is easier: Manager -> Assets.
-- -------------------------------------------------------------
-- R30 blocks: EXEC pkg_asset_admin.delete_asset(3001);  -- STR-LT-0001 has loans and tickets -> ORA-20417
-- R29 blocks: change STR-LT-0001 (Assigned) to 'In Repair' -> ORA-20416
-- R27 blocks: add a device with tag STR-LT-0001 again       -> ORA-20412

-- -------------------------------------------------------------
-- UNDO (only if you want to remove script 09 again)
-- -------------------------------------------------------------
-- DROP TRIGGER trg_asset_change_audit;
-- DROP PACKAGE pkg_asset_admin;
