-- =============================================================
-- STARS - Script 04: PL/SQL objects
-- 3 functions, 2 procedures, 6 triggers, 3 packages
-- Run AFTER script 03 (data is loaded first, then the rules are switched on)
-- =============================================================

-- =============================================================
-- PART A: FUNCTIONS
-- =============================================================

-- F1: SLA status of one ticket -> Met, Breached, On Track, At Risk, Overdue, N/A
CREATE OR REPLACE FUNCTION fn_sla_status (p_ticket_id IN ticket.ticket_id%TYPE)
RETURN VARCHAR2
IS
  v_due        ticket.due_at%TYPE;
  v_closed     ticket_status.is_closed_state%TYPE;
  v_target_hrs priority.resolution_hours%TYPE;
  v_resolved   resolution.resolved_at%TYPE;
  v_hours_left NUMBER;
BEGIN
  SELECT t.due_at, s.is_closed_state, p.resolution_hours
  INTO   v_due, v_closed, v_target_hrs
  FROM   ticket t
  JOIN   ticket_status s ON s.status_id   = t.status_id
  JOIN   priority p      ON p.priority_id = t.priority_id
  WHERE  t.ticket_id = p_ticket_id;

  BEGIN
    SELECT resolved_at INTO v_resolved FROM resolution WHERE ticket_id = p_ticket_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN v_resolved := NULL;   -- not solved yet
  END;

  IF v_resolved IS NOT NULL THEN
    IF v_resolved <= v_due THEN RETURN 'Met'; ELSE RETURN 'Breached'; END IF;
  ELSIF v_closed = 'Y' THEN
    RETURN 'N/A';                                  -- cancelled ticket
  END IF;

  v_hours_left := (CAST(v_due AS DATE) - SYSDATE) * 24;
  IF v_hours_left < 0 THEN
    RETURN 'Overdue';
  ELSIF v_hours_left < v_target_hrs * 0.25 THEN    -- less than 25% of the time left
    RETURN 'At Risk';
  ELSE
    RETURN 'On Track';
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN 'Unknown ticket';
END fn_sla_status;
/

-- F2: how many active (Open / In Progress) tickets a technician holds now
CREATE OR REPLACE FUNCTION fn_tech_open_tickets (p_tech_id IN technician.tech_id%TYPE)
RETURN NUMBER
IS
  v_count NUMBER := 0;
BEGIN
  SELECT COUNT(*)
  INTO   v_count
  FROM   ticket_assignment ta
  JOIN   ticket t        ON t.ticket_id = ta.ticket_id
  JOIN   ticket_status s ON s.status_id = t.status_id
  WHERE  ta.tech_id = p_tech_id
  AND    ta.unassigned_at IS NULL
  AND    s.status_name IN ('Open','In Progress');
  RETURN v_count;
END fn_tech_open_tickets;
/

-- F3: hours from ticket created to resolved (NULL if not solved)
CREATE OR REPLACE FUNCTION fn_hours_to_resolve (p_ticket_id IN ticket.ticket_id%TYPE)
RETURN NUMBER
IS
  v_hours NUMBER;
BEGIN
  SELECT (CAST(r.resolved_at AS DATE) - CAST(t.created_at AS DATE)) * 24
  INTO   v_hours
  FROM   ticket t
  JOIN   resolution r ON r.ticket_id = t.ticket_id
  WHERE  t.ticket_id = p_ticket_id;
  RETURN ROUND(v_hours, 2);
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN NULL;
END fn_hours_to_resolve;
/

-- =============================================================
-- PART B: PROCEDURES
-- =============================================================

-- P1: assign (or reassign) a ticket. Checks availability and workload limit.
CREATE OR REPLACE PROCEDURE sp_assign_ticket (
  p_ticket_id IN ticket.ticket_id%TYPE,
  p_tech_id   IN technician.tech_id%TYPE,
  p_note      IN ticket_assignment.assignment_note%TYPE DEFAULT NULL)
IS
  v_tech    technician%ROWTYPE;
  v_closed  ticket_status.is_closed_state%TYPE;
  v_open    NUMBER := 0;
  e_ticket_closed  EXCEPTION;
  e_not_available  EXCEPTION;
  e_overloaded     EXCEPTION;
BEGIN
  SELECT * INTO v_tech FROM technician WHERE tech_id = p_tech_id;

  SELECT s.is_closed_state INTO v_closed
  FROM   ticket t JOIN ticket_status s ON s.status_id = t.status_id
  WHERE  t.ticket_id = p_ticket_id;

  IF v_closed = 'Y' THEN RAISE e_ticket_closed; END IF;
  IF v_tech.is_available = 'N' THEN RAISE e_not_available; END IF;

  v_open := fn_tech_open_tickets(p_tech_id);
  IF v_open >= v_tech.max_open_tickets THEN RAISE e_overloaded; END IF;

  -- end the current assignment, if there is one (keeps history)
  UPDATE ticket_assignment
  SET    unassigned_at = SYSTIMESTAMP
  WHERE  ticket_id = p_ticket_id
  AND    unassigned_at IS NULL;

  INSERT INTO ticket_assignment (assignment_id, ticket_id, tech_id, assigned_at, assignment_note)
  VALUES (seq_ticket_assign.NEXTVAL, p_ticket_id, p_tech_id, SYSTIMESTAMP, p_note);

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Ticket ' || p_ticket_id || ' assigned to technician ' || p_tech_id || '.');
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20010, 'Ticket ' || p_ticket_id || ' or technician ' || p_tech_id || ' not found.');
  WHEN e_ticket_closed THEN
    RAISE_APPLICATION_ERROR(-20011, 'Ticket ' || p_ticket_id || ' is already closed.');
  WHEN e_not_available THEN
    RAISE_APPLICATION_ERROR(-20012, 'Technician ' || p_tech_id || ' is not available for new tickets.');
  WHEN e_overloaded THEN
    RAISE_APPLICATION_ERROR(-20013, 'Technician ' || p_tech_id || ' already has ' || v_open ||
                                    ' open tickets (limit ' || v_tech.max_open_tickets || ').');
END sp_assign_ticket;
/

-- P2: change a ticket's status and log it in TICKET_UPDATE.
-- The lifecycle rules are checked by trigger trg_ticket_bu.
CREATE OR REPLACE PROCEDURE sp_change_status (
  p_ticket_id  IN ticket.ticket_id%TYPE,
  p_new_status IN ticket_status.status_name%TYPE,
  p_tech_id    IN technician.tech_id%TYPE,
  p_note       IN ticket_update.update_text%TYPE DEFAULT NULL)
IS
  v_old_name ticket_status.status_name%TYPE;
  v_new_id   ticket_status.status_id%TYPE;
  v_new_name ticket_status.status_name%TYPE;
BEGIN
  SELECT s.status_name INTO v_old_name
  FROM   ticket t JOIN ticket_status s ON s.status_id = t.status_id
  WHERE  t.ticket_id = p_ticket_id;

  SELECT status_id, status_name INTO v_new_id, v_new_name
  FROM   ticket_status
  WHERE  UPPER(status_name) = UPPER(p_new_status);

  UPDATE ticket SET status_id = v_new_id WHERE ticket_id = p_ticket_id;

  INSERT INTO ticket_update (update_id, ticket_id, tech_id, update_type, old_value, new_value, update_text, is_internal, created_at)
  VALUES (seq_ticket_update.NEXTVAL, p_ticket_id, p_tech_id, 'Status', v_old_name, v_new_name, p_note, 'N', SYSTIMESTAMP);

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Ticket ' || p_ticket_id || ': ' || v_old_name || ' -> ' || v_new_name);
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20020, 'Ticket ' || p_ticket_id || ' or status "' || p_new_status || '" not found.');
END sp_change_status;
/

-- =============================================================
-- PART C: TRIGGERS
-- =============================================================

-- T1: before a new ticket is saved
--     rule 20: no new ticket on a retired asset
--     new tickets always start as Open
--     rule 4: due_at = created_at + priority resolution hours
--     ticket_id comes from the sequence if not given
CREATE OR REPLACE TRIGGER trg_ticket_bi
BEFORE INSERT ON ticket
FOR EACH ROW
DECLARE
  v_asset_status asset.asset_status%TYPE;
  v_hours        priority.resolution_hours%TYPE;
BEGIN
  IF :NEW.asset_id IS NOT NULL THEN
    SELECT asset_status INTO v_asset_status FROM asset WHERE asset_id = :NEW.asset_id;
    IF v_asset_status = 'Retired' THEN
      RAISE_APPLICATION_ERROR(-20004, 'Asset ' || :NEW.asset_id || ' is retired and cannot be linked to a new ticket.');
    END IF;
  END IF;

  SELECT status_id INTO :NEW.status_id FROM ticket_status WHERE status_name = 'Open';
  :NEW.closed_at := NULL;

  IF :NEW.created_at IS NULL THEN
    :NEW.created_at := SYSTIMESTAMP;
  END IF;

  SELECT resolution_hours INTO v_hours FROM priority WHERE priority_id = :NEW.priority_id;
  :NEW.due_at := :NEW.created_at + NUMTODSINTERVAL(v_hours, 'HOUR');

  IF :NEW.ticket_id IS NULL THEN
    :NEW.ticket_id := seq_ticket.NEXTVAL;
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    NULL;   -- bad asset or priority id: the foreign key will report it
END;
/

-- T2: before a ticket's status or priority changes
--     rule 8: status moves one step at a time (Cancelled only from Open / In Progress)
--     rule 9: Resolved / Closed need a resolution record
--     rule 4: a new priority means a new SLA deadline
CREATE OR REPLACE TRIGGER trg_ticket_bu
BEFORE UPDATE OF status_id, priority_id ON ticket
FOR EACH ROW
DECLARE
  v_old_order ticket_status.sort_order%TYPE;
  v_new       ticket_status%ROWTYPE;
  v_res_count NUMBER;
  v_hours     priority.resolution_hours%TYPE;
BEGIN
  IF UPDATING('PRIORITY_ID') AND :NEW.priority_id <> :OLD.priority_id THEN
    SELECT resolution_hours INTO v_hours FROM priority WHERE priority_id = :NEW.priority_id;
    :NEW.due_at := :NEW.created_at + NUMTODSINTERVAL(v_hours, 'HOUR');
  END IF;

  IF UPDATING('STATUS_ID') AND :NEW.status_id <> :OLD.status_id THEN
    SELECT sort_order INTO v_old_order FROM ticket_status WHERE status_id = :OLD.status_id;
    SELECT * INTO v_new FROM ticket_status WHERE status_id = :NEW.status_id;

    IF v_new.status_name = 'Cancelled' THEN
      IF v_old_order > 2 THEN
        RAISE_APPLICATION_ERROR(-20001, 'Only Open or In Progress tickets can be cancelled.');
      END IF;
    ELSIF v_new.sort_order <> v_old_order + 1 THEN
      RAISE_APPLICATION_ERROR(-20002, 'Ticket ' || :NEW.ticket_id ||
        ': status cannot skip or go back a step. Open -> In Progress -> Resolved -> Closed.');
    END IF;

    IF v_new.status_name IN ('Resolved','Closed') THEN
      SELECT COUNT(*) INTO v_res_count FROM resolution WHERE ticket_id = :NEW.ticket_id;
      IF v_res_count = 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'Ticket ' || :NEW.ticket_id ||
          ' has no resolution. Record the fix before resolving or closing.');
      END IF;
    END IF;

    IF v_new.is_closed_state = 'Y' THEN
      :NEW.closed_at := SYSTIMESTAMP;
    END IF;
  END IF;
END;
/

-- T3: asset assignment rules
--     rule 20: retired (or in repair) assets cannot be handed out
--     rule 19: an asset already held must be returned first
--     keeps ASSET.asset_status in step: Assigned on hand-out, In Stock on return
CREATE OR REPLACE TRIGGER trg_asset_assignment_biu
BEFORE INSERT OR UPDATE OF returned_date ON asset_assignment
FOR EACH ROW
DECLARE
  v_status asset.asset_status%TYPE;
BEGIN
  IF INSERTING THEN
    SELECT asset_status INTO v_status FROM asset WHERE asset_id = :NEW.asset_id;

    IF v_status = 'Retired' THEN
      RAISE_APPLICATION_ERROR(-20005, 'Asset ' || :NEW.asset_id || ' is retired and cannot be assigned.');
    ELSIF v_status = 'In Repair' THEN
      RAISE_APPLICATION_ERROR(-20006, 'Asset ' || :NEW.asset_id || ' is in repair.');
    ELSIF v_status = 'Assigned' AND :NEW.returned_date IS NULL THEN
      RAISE_APPLICATION_ERROR(-20007, 'Asset ' || :NEW.asset_id || ' is already assigned. Return it first.');
    END IF;

    IF :NEW.returned_date IS NULL THEN
      UPDATE asset SET asset_status = 'Assigned' WHERE asset_id = :NEW.asset_id;
    END IF;

  ELSIF UPDATING AND :OLD.returned_date IS NULL AND :NEW.returned_date IS NOT NULL THEN
    UPDATE asset SET asset_status = 'In Stock'
    WHERE  asset_id = :NEW.asset_id AND asset_status = 'Assigned';
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20009, 'Asset ' || :NEW.asset_id || ' not found.');
END;
/

-- T4: rule 14 - an employee with open tickets or assets cannot be deleted
CREATE OR REPLACE TRIGGER trg_employee_bd
BEFORE DELETE ON employee
FOR EACH ROW
DECLARE
  v_open_tickets NUMBER;
  v_assets       NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_open_tickets
  FROM   ticket t JOIN ticket_status s ON s.status_id = t.status_id
  WHERE  t.requester_emp_id = :OLD.emp_id
  AND    s.is_closed_state = 'N';

  SELECT COUNT(*) INTO v_assets
  FROM   asset_assignment
  WHERE  emp_id = :OLD.emp_id
  AND    returned_date IS NULL;

  IF v_open_tickets > 0 OR v_assets > 0 THEN
    RAISE_APPLICATION_ERROR(-20008, 'Employee ' || :OLD.emp_id || ' has ' || v_open_tickets ||
      ' open ticket(s) and ' || v_assets || ' asset(s). Set is_active = ''N'' instead of deleting.');
  END IF;
END;
/

-- T5: audit trail for every insert, update and delete on TICKET
CREATE OR REPLACE TRIGGER trg_ticket_audit
AFTER INSERT OR UPDATE OR DELETE ON ticket
FOR EACH ROW
DECLARE
  v_action audit_log.action%TYPE;
  v_id     ticket.ticket_id%TYPE;
  v_detail audit_log.details%TYPE;
BEGIN
  IF INSERTING THEN
    v_action := 'INSERT';
    v_id     := :NEW.ticket_id;
    v_detail := 'New ticket: ' || SUBSTR(:NEW.title, 1, 100);
  ELSIF UPDATING THEN
    v_action := 'UPDATE';
    v_id     := :NEW.ticket_id;
    v_detail := 'status ' || :OLD.status_id || ' -> ' || :NEW.status_id ||
                ', priority ' || :OLD.priority_id || ' -> ' || :NEW.priority_id;
  ELSE
    v_action := 'DELETE';
    v_id     := :OLD.ticket_id;
    v_detail := 'Deleted ticket: ' || SUBSTR(:OLD.title, 1, 100);
  END IF;

  INSERT INTO audit_log (audit_id, table_name, action, record_id, changed_by, changed_at, details)
  VALUES (seq_audit.NEXTVAL, 'TICKET', v_action, v_id, USER, SYSTIMESTAMP, v_detail);
END;
/

-- T6: audit trail when an asset changes status (fires "behind the scenes" after T3)
CREATE OR REPLACE TRIGGER trg_asset_audit
AFTER UPDATE OF asset_status ON asset
FOR EACH ROW
WHEN (OLD.asset_status <> NEW.asset_status)
BEGIN
  INSERT INTO audit_log (audit_id, table_name, action, record_id, changed_by, changed_at, details)
  VALUES (seq_audit.NEXTVAL, 'ASSET', 'UPDATE', :NEW.asset_id, USER, SYSTIMESTAMP,
          'asset_status ' || :OLD.asset_status || ' -> ' || :NEW.asset_status);
END;
/

-- =============================================================
-- PART D: PACKAGES
-- =============================================================

-- ---------- PACKAGE 1: pkg_ticket (ticket life cycle) ----------
CREATE OR REPLACE PACKAGE pkg_ticket AS
  FUNCTION create_ticket (
    p_requester_id IN ticket.requester_emp_id%TYPE,
    p_category     IN category.category_name%TYPE,
    p_priority     IN priority.priority_name%TYPE,
    p_title        IN ticket.title%TYPE,
    p_description  IN ticket.description%TYPE,
    p_channel      IN ticket.channel%TYPE  DEFAULT 'Portal',
    p_asset_id     IN ticket.asset_id%TYPE DEFAULT NULL
  ) RETURN ticket.ticket_id%TYPE;

  PROCEDURE change_priority (
    p_ticket_id IN ticket.ticket_id%TYPE,
    p_priority  IN priority.priority_name%TYPE,
    p_tech_id   IN technician.tech_id%TYPE,
    p_reason    IN ticket_update.update_text%TYPE);

  PROCEDURE resolve_ticket (
    p_ticket_id  IN resolution.ticket_id%TYPE,
    p_tech_id    IN resolution.tech_id%TYPE,
    p_code       IN resolution.resolution_code%TYPE,
    p_root_cause IN resolution.root_cause%TYPE,
    p_notes      IN resolution.resolution_notes%TYPE);

  PROCEDURE close_ticket (
    p_ticket_id IN ticket.ticket_id%TYPE,
    p_tech_id   IN technician.tech_id%TYPE);

  FUNCTION reopen_ticket (
    p_ticket_id IN ticket.ticket_id%TYPE,
    p_reason    IN ticket.description%TYPE
  ) RETURN ticket.ticket_id%TYPE;
END pkg_ticket;
/

CREATE OR REPLACE PACKAGE BODY pkg_ticket AS

  -- private helper (not in the spec, so only this package can use it)
  FUNCTION is_active_employee (p_emp_id IN employee.emp_id%TYPE) RETURN BOOLEAN IS
    v_flag employee.is_active%TYPE;
  BEGIN
    SELECT is_active INTO v_flag FROM employee WHERE emp_id = p_emp_id;
    RETURN v_flag = 'Y';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN FALSE;
  END is_active_employee;

  FUNCTION create_ticket (
    p_requester_id IN ticket.requester_emp_id%TYPE,
    p_category     IN category.category_name%TYPE,
    p_priority     IN priority.priority_name%TYPE,
    p_title        IN ticket.title%TYPE,
    p_description  IN ticket.description%TYPE,
    p_channel      IN ticket.channel%TYPE  DEFAULT 'Portal',
    p_asset_id     IN ticket.asset_id%TYPE DEFAULT NULL
  ) RETURN ticket.ticket_id%TYPE
  IS
    v_cat_id   category.category_id%TYPE;
    v_pri_id   priority.priority_id%TYPE;
    v_new_id   ticket.ticket_id%TYPE;
    e_inactive EXCEPTION;
  BEGIN
    IF NOT is_active_employee(p_requester_id) THEN
      RAISE e_inactive;
    END IF;

    SELECT category_id INTO v_cat_id FROM category WHERE UPPER(category_name) = UPPER(p_category);
    SELECT priority_id INTO v_pri_id FROM priority WHERE UPPER(priority_name) = UPPER(p_priority);

    -- trigger trg_ticket_bi sets ticket_id, status (Open) and due_at
    INSERT INTO ticket (requester_emp_id, asset_id, category_id, priority_id, title, description, channel)
    VALUES (p_requester_id, p_asset_id, v_cat_id, v_pri_id, p_title, p_description, p_channel)
    RETURNING ticket_id INTO v_new_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Created ticket ' || v_new_id || ': ' || p_title);
    RETURN v_new_id;
  EXCEPTION
    WHEN e_inactive THEN
      RAISE_APPLICATION_ERROR(-20101, 'Employee ' || p_requester_id || ' is not an active employee.');
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20102, 'Category "' || p_category || '" or priority "' || p_priority || '" not found.');
  END create_ticket;

  PROCEDURE change_priority (
    p_ticket_id IN ticket.ticket_id%TYPE,
    p_priority  IN priority.priority_name%TYPE,
    p_tech_id   IN technician.tech_id%TYPE,
    p_reason    IN ticket_update.update_text%TYPE)
  IS
    v_tech     technician.tech_id%TYPE;
    v_old_name priority.priority_name%TYPE;
    v_new_id   priority.priority_id%TYPE;
    v_new_name priority.priority_name%TYPE;
  BEGIN
    -- rule 11: only a technician or manager can change priority
    SELECT tech_id INTO v_tech FROM technician WHERE tech_id = p_tech_id;

    SELECT p.priority_name INTO v_old_name
    FROM   ticket t JOIN priority p ON p.priority_id = t.priority_id
    WHERE  t.ticket_id = p_ticket_id;

    SELECT priority_id, priority_name INTO v_new_id, v_new_name
    FROM   priority WHERE UPPER(priority_name) = UPPER(p_priority);

    UPDATE ticket SET priority_id = v_new_id WHERE ticket_id = p_ticket_id;   -- trigger moves due_at

    INSERT INTO ticket_update (update_id, ticket_id, tech_id, update_type, old_value, new_value, update_text)
    VALUES (seq_ticket_update.NEXTVAL, p_ticket_id, p_tech_id, 'Priority', v_old_name, v_new_name, p_reason);

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Ticket ' || p_ticket_id || ' priority: ' || v_old_name || ' -> ' || v_new_name);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20103, 'Ticket, technician or priority not found. Only technicians can change priority.');
  END change_priority;

  PROCEDURE resolve_ticket (
    p_ticket_id  IN resolution.ticket_id%TYPE,
    p_tech_id    IN resolution.tech_id%TYPE,
    p_code       IN resolution.resolution_code%TYPE,
    p_root_cause IN resolution.root_cause%TYPE,
    p_notes      IN resolution.resolution_notes%TYPE)
  IS
    v_status       ticket_status.status_name%TYPE;
    e_wrong_status EXCEPTION;
  BEGIN
    SELECT s.status_name INTO v_status
    FROM   ticket t JOIN ticket_status s ON s.status_id = t.status_id
    WHERE  t.ticket_id = p_ticket_id;

    IF v_status <> 'In Progress' THEN
      RAISE e_wrong_status;
    END IF;

    INSERT INTO resolution (resolution_id, ticket_id, tech_id, resolution_code, root_cause, resolution_notes, resolved_at)
    VALUES (seq_resolution.NEXTVAL, p_ticket_id, p_tech_id, p_code, p_root_cause, p_notes, SYSTIMESTAMP);

    sp_change_status(p_ticket_id, 'Resolved', p_tech_id, SUBSTR('Resolved: ' || p_notes, 1, 4000));
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20104, 'Ticket ' || p_ticket_id || ' not found.');
    WHEN e_wrong_status THEN
      RAISE_APPLICATION_ERROR(-20105, 'Ticket ' || p_ticket_id || ' must be In Progress to be resolved. It is ' || v_status || '.');
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20106, 'Ticket ' || p_ticket_id || ' already has a resolution.');
  END resolve_ticket;

  PROCEDURE close_ticket (
    p_ticket_id IN ticket.ticket_id%TYPE,
    p_tech_id   IN technician.tech_id%TYPE)
  IS
  BEGIN
    sp_change_status(p_ticket_id, 'Closed', p_tech_id, 'Closed after the user confirmed the fix.');
  END close_ticket;

  FUNCTION reopen_ticket (
    p_ticket_id IN ticket.ticket_id%TYPE,
    p_reason    IN ticket.description%TYPE
  ) RETURN ticket.ticket_id%TYPE
  IS
    v_old          ticket%ROWTYPE;
    v_status       ticket_status.status_name%TYPE;
    v_new_id       ticket.ticket_id%TYPE;
    e_not_finished EXCEPTION;
  BEGIN
    SELECT * INTO v_old FROM ticket WHERE ticket_id = p_ticket_id;
    SELECT status_name INTO v_status FROM ticket_status WHERE status_id = v_old.status_id;

    IF v_status NOT IN ('Resolved','Closed') THEN
      RAISE e_not_finished;
    END IF;

    -- rule 13: the new ticket points back to the original
    INSERT INTO ticket (requester_emp_id, asset_id, category_id, priority_id, title, description, original_ticket_id, channel)
    VALUES (v_old.requester_emp_id, v_old.asset_id, v_old.category_id, v_old.priority_id,
            SUBSTR('Reopened: ' || v_old.title, 1, 150), p_reason, v_old.ticket_id, v_old.channel)
    RETURNING ticket_id INTO v_new_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Ticket ' || p_ticket_id || ' reopened as ticket ' || v_new_id || '.');
    RETURN v_new_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20107, 'Ticket ' || p_ticket_id || ' not found.');
    WHEN e_not_finished THEN
      RAISE_APPLICATION_ERROR(-20108, 'Only Resolved or Closed tickets can be reopened. Ticket ' ||
                                      p_ticket_id || ' is ' || v_status || '.');
  END reopen_ticket;

END pkg_ticket;
/

-- ---------- PACKAGE 2: pkg_asset (asset life cycle) ----------
CREATE OR REPLACE PACKAGE pkg_asset AS
  PROCEDURE assign_asset (
    p_asset_id IN asset.asset_id%TYPE,
    p_emp_id   IN employee.emp_id%TYPE,
    p_notes    IN asset_assignment.condition_notes%TYPE DEFAULT NULL);

  PROCEDURE return_asset (
    p_asset_id IN asset.asset_id%TYPE,
    p_notes    IN asset_assignment.condition_notes%TYPE DEFAULT NULL);

  PROCEDURE retire_asset (p_asset_id IN asset.asset_id%TYPE);

  FUNCTION warranty_days_left (p_asset_id IN asset.asset_id%TYPE) RETURN NUMBER;

  PROCEDURE print_history (p_asset_tag IN asset.asset_tag%TYPE);
END pkg_asset;
/

CREATE OR REPLACE PACKAGE BODY pkg_asset AS

  PROCEDURE assign_asset (
    p_asset_id IN asset.asset_id%TYPE,
    p_emp_id   IN employee.emp_id%TYPE,
    p_notes    IN asset_assignment.condition_notes%TYPE DEFAULT NULL)
  IS
    v_active   employee.is_active%TYPE;
    e_inactive EXCEPTION;
  BEGIN
    SELECT is_active INTO v_active FROM employee WHERE emp_id = p_emp_id;
    IF v_active = 'N' THEN
      RAISE e_inactive;
    END IF;

    -- trigger trg_asset_assignment_biu checks the asset and sets it to Assigned
    INSERT INTO asset_assignment (assignment_id, asset_id, emp_id, assigned_date, condition_notes)
    VALUES (seq_asset_assign.NEXTVAL, p_asset_id, p_emp_id, SYSDATE, p_notes);

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Asset ' || p_asset_id || ' assigned to employee ' || p_emp_id || '.');
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20201, 'Employee ' || p_emp_id || ' not found.');
    WHEN e_inactive THEN
      RAISE_APPLICATION_ERROR(-20202, 'Employee ' || p_emp_id || ' is inactive and cannot receive assets.');
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20203, 'Asset ' || p_asset_id || ' is already assigned. Return it first.');
  END assign_asset;

  PROCEDURE return_asset (
    p_asset_id IN asset.asset_id%TYPE,
    p_notes    IN asset_assignment.condition_notes%TYPE DEFAULT NULL)
  IS
  BEGIN
    UPDATE asset_assignment
    SET    returned_date   = SYSDATE,
           condition_notes = NVL(p_notes, condition_notes)
    WHERE  asset_id = p_asset_id
    AND    returned_date IS NULL;

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20204, 'Asset ' || p_asset_id || ' is not assigned to anyone.');
    END IF;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Asset ' || p_asset_id || ' returned to stock.');
  END return_asset;

  PROCEDURE retire_asset (p_asset_id IN asset.asset_id%TYPE)
  IS
    v_asset    asset%ROWTYPE;
    v_open_tix NUMBER;
    e_in_use   EXCEPTION;
  BEGIN
    SELECT * INTO v_asset FROM asset WHERE asset_id = p_asset_id;

    SELECT COUNT(*) INTO v_open_tix
    FROM   ticket t JOIN ticket_status s ON s.status_id = t.status_id
    WHERE  t.asset_id = p_asset_id
    AND    s.is_closed_state = 'N';

    IF v_asset.asset_status = 'Assigned' OR v_open_tix > 0 THEN
      RAISE e_in_use;
    END IF;

    UPDATE asset SET asset_status = 'Retired' WHERE asset_id = p_asset_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Asset ' || v_asset.asset_tag || ' retired.');
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20205, 'Asset ' || p_asset_id || ' not found.');
    WHEN e_in_use THEN
      RAISE_APPLICATION_ERROR(-20206, 'Asset ' || v_asset.asset_tag || ' is still assigned or has open tickets.');
  END retire_asset;

  FUNCTION warranty_days_left (p_asset_id IN asset.asset_id%TYPE) RETURN NUMBER
  IS
    v_end asset.warranty_end_date%TYPE;
  BEGIN
    SELECT warranty_end_date INTO v_end FROM asset WHERE asset_id = p_asset_id;
    RETURN TRUNC(v_end) - TRUNC(SYSDATE);   -- negative = expired, NULL = no warranty
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END warranty_days_left;

  PROCEDURE print_history (p_asset_tag IN asset.asset_tag%TYPE)
  IS
    -- cursor with a parameter
    CURSOR c_hist (cp_tag asset.asset_tag%TYPE) IS
      SELECT e.first_name || ' ' || e.last_name AS holder,
             aa.assigned_date,
             aa.returned_date
      FROM   asset a
      JOIN   asset_assignment aa ON aa.asset_id = a.asset_id
      JOIN   employee e          ON e.emp_id    = aa.emp_id
      WHERE  a.asset_tag = cp_tag
      ORDER BY aa.assigned_date;

    CURSOR c_tix (cp_tag asset.asset_tag%TYPE) IS
      SELECT t.ticket_id, t.title
      FROM   ticket t JOIN asset a ON a.asset_id = t.asset_id
      WHERE  a.asset_tag = cp_tag
      ORDER BY t.ticket_id;

    v_found BOOLEAN := FALSE;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- History for asset ' || p_asset_tag || ' ---');
    FOR rec IN c_hist(p_asset_tag) LOOP
      v_found := TRUE;
      DBMS_OUTPUT.PUT_LINE('  ' || RPAD(rec.holder, 20) ||
                           TO_CHAR(rec.assigned_date, 'YYYY-MM-DD') || ' to ' ||
                           NVL(TO_CHAR(rec.returned_date, 'YYYY-MM-DD'), 'now'));
    END LOOP;
    IF NOT v_found THEN
      DBMS_OUTPUT.PUT_LINE('  No assignments found.');
    END IF;

    FOR rec IN c_tix(p_asset_tag) LOOP
      DBMS_OUTPUT.PUT_LINE('  Ticket ' || rec.ticket_id || ': ' || rec.title);
    END LOOP;
  END print_history;

END pkg_asset;
/

-- ---------- PACKAGE 3: pkg_report (management reports) ----------
CREATE OR REPLACE PACKAGE pkg_report AS
  c_warn_pct CONSTANT NUMBER := 80;   -- workload warning level in %

  PROCEDURE sla_report;
  PROCEDURE workload_report;
  PROCEDURE overdue_tickets;
  PROCEDURE recurring_issues (p_min_count IN NUMBER DEFAULT 2);
  FUNCTION  dept_ticket_count (p_dept_name IN department.dept_name%TYPE) RETURN NUMBER;
END pkg_report;
/

CREATE OR REPLACE PACKAGE BODY pkg_report AS

  PROCEDURE sla_report IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- SLA compliance by priority ---');
    FOR rec IN (SELECT * FROM vw_sla_compliance ORDER BY target_hours) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(rec.priority_name, 10) ||
                           ' target ' || LPAD(rec.target_hours, 3) || 'h' ||
                           '  resolved ' || rec.resolved_tickets ||
                           '  met ' || rec.met_sla ||
                           '  (' || NVL(TO_CHAR(rec.sla_met_pct), '-') || '%)');
    END LOOP;
  END sla_report;

  PROCEDURE workload_report IS
    CURSOR c_load IS
      SELECT * FROM vw_technician_workload ORDER BY load_pct DESC, technician;
    r_load c_load%ROWTYPE;          -- record based on the cursor
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Technician workload ---');
    OPEN c_load;
    LOOP
      FETCH c_load INTO r_load;
      EXIT WHEN c_load%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(RPAD(r_load.technician, 18) ||
                           LPAD(r_load.open_tickets, 3) || ' of ' || LPAD(r_load.max_open_tickets, 2) || '  ' ||
                           CASE
                             WHEN r_load.is_available = 'N'         THEN 'NOT AVAILABLE'
                             WHEN r_load.load_pct >= c_warn_pct     THEN 'NEAR LIMIT'
                             ELSE 'OK'
                           END);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(c_load%ROWCOUNT || ' technicians checked.');
    CLOSE c_load;
  END workload_report;

  PROCEDURE overdue_tickets IS
    CURSOR c_active IS
      SELECT t.ticket_id, t.title, p.priority_name
      FROM   ticket t
      JOIN   priority p      ON p.priority_id = t.priority_id
      JOIN   ticket_status s ON s.status_id   = t.status_id
      WHERE  s.status_name IN ('Open','In Progress')
      ORDER BY t.due_at;
    v_sla   VARCHAR2(20);
    v_count PLS_INTEGER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Tickets overdue or at risk ---');
    FOR rec IN c_active LOOP
      v_sla := fn_sla_status(rec.ticket_id);
      IF v_sla IN ('Overdue','At Risk') THEN
        v_count := v_count + 1;
        DBMS_OUTPUT.PUT_LINE(rec.ticket_id || '  ' || RPAD(v_sla, 9) || RPAD(rec.priority_name, 9) ||
                             SUBSTR(rec.title, 1, 40));
      END IF;
    END LOOP;
    IF v_count = 0 THEN
      DBMS_OUTPUT.PUT_LINE('None. All active tickets are on track.');
    END IF;
  END overdue_tickets;

  PROCEDURE recurring_issues (p_min_count IN NUMBER DEFAULT 2) IS
    CURSOR c_issue (cp_min NUMBER) IS
      SELECT c.category_name, r.root_cause, COUNT(*) AS times_seen
      FROM   resolution r
      JOIN   ticket t   ON t.ticket_id   = r.ticket_id
      JOIN   category c ON c.category_id = t.category_id
      WHERE  r.root_cause IS NOT NULL
      GROUP BY c.category_name, r.root_cause
      HAVING COUNT(*) >= cp_min
      ORDER BY times_seen DESC;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Root causes seen ' || p_min_count || '+ times ---');
    FOR rec IN c_issue(p_min_count) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(rec.category_name, 15) || RPAD(rec.root_cause, 30) || rec.times_seen || ' times');
    END LOOP;
  END recurring_issues;

  FUNCTION dept_ticket_count (p_dept_name IN department.dept_name%TYPE) RETURN NUMBER IS
    v_dept_id department.dept_id%TYPE;
    v_count   NUMBER;
  BEGIN
    SELECT dept_id INTO v_dept_id FROM department WHERE UPPER(dept_name) = UPPER(p_dept_name);

    SELECT COUNT(*) INTO v_count
    FROM   ticket t JOIN employee e ON e.emp_id = t.requester_emp_id
    WHERE  e.dept_id = v_dept_id;

    RETURN v_count;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20301, 'Department "' || p_dept_name || '" not found.');
  END dept_ticket_count;

END pkg_report;
/

-- Check that everything compiled (STATUS should be VALID for all)
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION','PROCEDURE','TRIGGER','PACKAGE','PACKAGE BODY')
ORDER BY object_type, object_name;
