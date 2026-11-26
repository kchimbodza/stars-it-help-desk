-- =============================================================
-- STARS - Script 07: Staff administration (manager adds people)
-- 1 package (pkg_staff), 1 trigger (trg_employee_audit)
-- The manager can add, edit, switch off and delete people.
-- Run AFTER scripts 01 to 06. It adds NO rows by itself.
-- People are added from the app: Manager -> People -> Add a person.
-- Safe to run again (CREATE OR REPLACE).
-- =============================================================

-- -------------------------------------------------------------
-- P4: pkg_staff - add people, give them a support role, switch them on or off
-- Business rules:
--   R21  Email must be unique and look like an email (also checked by uq_emp_email, ck_emp_email)
--   R22  Technicians and managers must work in Information Technology
--   R23  A technician who still holds active tickets cannot be made inactive
--   R24  Inactive people cannot be given a support role
--   R25  A technician with ticket history cannot go back to Employee (the history needs the TECHNICIAN row)
--   R26  A person with any history cannot be deleted. Make them inactive instead.
-- -------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_staff AS
  -- Adds one person. p_role is 'Employee', 'Technician' or 'Manager'.
  -- For Technician and Manager it also adds the TECHNICIAN row in the same transaction.
  -- Returns the new emp_id.
  FUNCTION add_person (
    p_first_name  IN employee.first_name%TYPE,
    p_last_name   IN employee.last_name%TYPE,
    p_email       IN employee.email%TYPE,
    p_dept_name   IN department.dept_name%TYPE,
    p_job_title   IN employee.job_title%TYPE,
    p_role        IN VARCHAR2,
    p_team_name   IN support_team.team_name%TYPE DEFAULT NULL,
    p_tech_level  IN technician.tech_level%TYPE  DEFAULT NULL
  ) RETURN employee.emp_id%TYPE;

  -- Switches a person on ('Y') or off ('N'). Technicians are also made unavailable.
  PROCEDURE set_active (
    p_emp_id  IN employee.emp_id%TYPE,
    p_active  IN employee.is_active%TYPE
  );

  -- Changes a person's details and role. Same rules as add_person, plus R24 and R25.
  PROCEDURE update_person (
    p_emp_id      IN employee.emp_id%TYPE,
    p_first_name  IN employee.first_name%TYPE,
    p_last_name   IN employee.last_name%TYPE,
    p_email       IN employee.email%TYPE,
    p_dept_name   IN department.dept_name%TYPE,
    p_job_title   IN employee.job_title%TYPE,
    p_role        IN VARCHAR2,
    p_team_name   IN support_team.team_name%TYPE DEFAULT NULL,
    p_tech_level  IN technician.tech_level%TYPE  DEFAULT NULL
  );

  -- Deletes a person who has no history at all (R26).
  PROCEDURE delete_person (
    p_emp_id  IN employee.emp_id%TYPE
  );
END pkg_staff;
/

CREATE OR REPLACE PACKAGE BODY pkg_staff AS

  FUNCTION add_person (
    p_first_name  IN employee.first_name%TYPE,
    p_last_name   IN employee.last_name%TYPE,
    p_email       IN employee.email%TYPE,
    p_dept_name   IN department.dept_name%TYPE,
    p_job_title   IN employee.job_title%TYPE,
    p_role        IN VARCHAR2,
    p_team_name   IN support_team.team_name%TYPE DEFAULT NULL,
    p_tech_level  IN technician.tech_level%TYPE  DEFAULT NULL
  ) RETURN employee.emp_id%TYPE
  IS
    v_dept_id  department.dept_id%TYPE;
    v_team_id  support_team.team_id%TYPE;
    v_emp_id   employee.emp_id%TYPE;
    v_level    technician.tech_level%TYPE;
    v_email    employee.email%TYPE := LOWER(TRIM(p_email));
    v_count    NUMBER;
  BEGIN
    IF TRIM(p_first_name) IS NULL OR TRIM(p_last_name) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20401, 'First name and last name are required.');
    END IF;

    IF p_role NOT IN ('Employee', 'Technician', 'Manager') THEN
      RAISE_APPLICATION_ERROR(-20402, 'Role must be Employee, Technician or Manager.');
    END IF;

    -- R21: unique email (friendly message before the UNIQUE constraint fires)
    SELECT COUNT(*) INTO v_count FROM employee WHERE LOWER(email) = v_email;
    IF v_count > 0 THEN
      RAISE_APPLICATION_ERROR(-20403, 'Email ' || v_email || ' is already used by another employee.');
    END IF;

    BEGIN
      SELECT dept_id INTO v_dept_id FROM department WHERE dept_name = p_dept_name;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20404, 'Department "' || p_dept_name || '" not found.');
    END;

    -- R22: support staff must be in IT
    IF p_role <> 'Employee' AND p_dept_name <> 'Information Technology' THEN
      RAISE_APPLICATION_ERROR(-20405, 'Technicians and managers must be in Information Technology, not ' || p_dept_name || '.');
    END IF;

    INSERT INTO employee (emp_id, dept_id, first_name, last_name, email, phone, job_title, hire_date, is_active)
    VALUES (seq_emp.NEXTVAL, v_dept_id, TRIM(p_first_name), TRIM(p_last_name), v_email, NULL,
            TRIM(p_job_title), TRUNC(SYSDATE), 'Y')
    RETURNING emp_id INTO v_emp_id;

    IF p_role <> 'Employee' THEN
      BEGIN
        SELECT team_id INTO v_team_id FROM support_team WHERE team_name = p_team_name;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          RAISE_APPLICATION_ERROR(-20404, 'Support team "' || p_team_name || '" not found.');
      END;

      IF p_role = 'Manager' THEN
        v_level := 'Manager';
      ELSE
        v_level := NVL(p_tech_level, 'Junior');
      END IF;

      -- ck_tech_level still checks the level value
      INSERT INTO technician (tech_id, emp_id, team_id, tech_level, max_open_tickets, is_available)
      VALUES (seq_tech.NEXTVAL, v_emp_id, v_team_id, v_level,
              CASE v_level WHEN 'Manager' THEN 20 WHEN 'Junior' THEN 10 ELSE 15 END, 'Y');
    END IF;

    COMMIT;  -- employee and technician rows are saved together, or not at all
    RETURN v_emp_id;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END add_person;


  PROCEDURE set_active (
    p_emp_id  IN employee.emp_id%TYPE,
    p_active  IN employee.is_active%TYPE
  )
  IS
    v_count  NUMBER;
  BEGIN
    IF p_active NOT IN ('Y', 'N') THEN
      RAISE_APPLICATION_ERROR(-20402, 'Active must be Y or N.');
    END IF;

    SELECT COUNT(*) INTO v_count FROM employee WHERE emp_id = p_emp_id;
    IF v_count = 0 THEN
      RAISE_APPLICATION_ERROR(-20404, 'Employee ' || p_emp_id || ' not found.');
    END IF;

    IF p_active = 'N' THEN
      -- R23: technician still working on tickets
      SELECT COUNT(*) INTO v_count
      FROM   ticket_assignment ta
      JOIN   technician tc   ON tc.tech_id = ta.tech_id
      JOIN   ticket t        ON t.ticket_id = ta.ticket_id
      JOIN   ticket_status s ON s.status_id = t.status_id
      WHERE  tc.emp_id = p_emp_id
      AND    ta.unassigned_at IS NULL
      AND    s.is_closed_state = 'N';

      IF v_count > 0 THEN
        RAISE_APPLICATION_ERROR(-20406, 'Employee ' || p_emp_id || ' is the technician on ' || v_count ||
          ' active ticket(s). Reassign them first.');
      END IF;

      UPDATE technician SET is_available = 'N' WHERE emp_id = p_emp_id;
    ELSE
      UPDATE technician SET is_available = 'Y' WHERE emp_id = p_emp_id;
    END IF;

    UPDATE employee SET is_active = p_active WHERE emp_id = p_emp_id;
    COMMIT;
  END set_active;


  -- How many ticket records a technician has (assignments, updates, fixes).
  FUNCTION tech_history (p_tech_id IN technician.tech_id%TYPE) RETURN NUMBER
  IS
    v_total NUMBER;
  BEGIN
    SELECT (SELECT COUNT(*) FROM ticket_assignment WHERE tech_id = p_tech_id)
         + (SELECT COUNT(*) FROM ticket_update     WHERE tech_id = p_tech_id)
         + (SELECT COUNT(*) FROM resolution        WHERE tech_id = p_tech_id)
    INTO   v_total
    FROM   dual;
    RETURN v_total;
  END tech_history;


  PROCEDURE update_person (
    p_emp_id      IN employee.emp_id%TYPE,
    p_first_name  IN employee.first_name%TYPE,
    p_last_name   IN employee.last_name%TYPE,
    p_email       IN employee.email%TYPE,
    p_dept_name   IN department.dept_name%TYPE,
    p_job_title   IN employee.job_title%TYPE,
    p_role        IN VARCHAR2,
    p_team_name   IN support_team.team_name%TYPE DEFAULT NULL,
    p_tech_level  IN technician.tech_level%TYPE  DEFAULT NULL
  )
  IS
    v_active   employee.is_active%TYPE;
    v_dept_id  department.dept_id%TYPE;
    v_team_id  support_team.team_id%TYPE;
    v_tech_id  technician.tech_id%TYPE;
    v_level    technician.tech_level%TYPE;
    v_email    employee.email%TYPE := LOWER(TRIM(p_email));
    v_count    NUMBER;
  BEGIN
    BEGIN
      SELECT is_active INTO v_active FROM employee WHERE emp_id = p_emp_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20404, 'Employee ' || p_emp_id || ' not found.');
    END;

    IF TRIM(p_first_name) IS NULL OR TRIM(p_last_name) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20401, 'First name and last name are required.');
    END IF;
    IF p_role NOT IN ('Employee', 'Technician', 'Manager') THEN
      RAISE_APPLICATION_ERROR(-20402, 'Role must be Employee, Technician or Manager.');
    END IF;

    -- R21: the email must not belong to someone else
    SELECT COUNT(*) INTO v_count FROM employee WHERE LOWER(email) = v_email AND emp_id <> p_emp_id;
    IF v_count > 0 THEN
      RAISE_APPLICATION_ERROR(-20403, 'Email ' || v_email || ' is already used by another employee.');
    END IF;

    BEGIN
      SELECT dept_id INTO v_dept_id FROM department WHERE dept_name = p_dept_name;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20404, 'Department "' || p_dept_name || '" not found.');
    END;

    -- R22 and R24
    IF p_role <> 'Employee' AND p_dept_name <> 'Information Technology' THEN
      RAISE_APPLICATION_ERROR(-20405, 'Technicians and managers must be in Information Technology, not ' || p_dept_name || '.');
    END IF;
    IF p_role <> 'Employee' AND v_active = 'N' THEN
      RAISE_APPLICATION_ERROR(-20409, 'Employee ' || p_emp_id || ' is inactive. Make them active before giving them a support role.');
    END IF;

    -- Their technician row, if they have one
    BEGIN
      SELECT tech_id INTO v_tech_id FROM technician WHERE emp_id = p_emp_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN v_tech_id := NULL;
    END;

    UPDATE employee
    SET    first_name = TRIM(p_first_name),
           last_name  = TRIM(p_last_name),
           email      = v_email,
           dept_id    = v_dept_id,
           job_title  = TRIM(p_job_title)
    WHERE  emp_id = p_emp_id;

    IF p_role = 'Employee' THEN
      IF v_tech_id IS NOT NULL THEN
        -- R25: keep the TECHNICIAN row if tickets point to it
        IF tech_history(v_tech_id) > 0 THEN
          RAISE_APPLICATION_ERROR(-20407, 'Employee ' || p_emp_id || ' has ticket history as a technician, so the role cannot go back to Employee. Make them inactive instead.');
        END IF;
        DELETE FROM technician WHERE tech_id = v_tech_id;
      END IF;
    ELSE
      BEGIN
        SELECT team_id INTO v_team_id FROM support_team WHERE team_name = p_team_name;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          RAISE_APPLICATION_ERROR(-20404, 'Support team "' || p_team_name || '" not found.');
      END;

      IF p_role = 'Manager' THEN
        v_level := 'Manager';
      ELSE
        v_level := NVL(p_tech_level, 'Junior');
      END IF;

      IF v_tech_id IS NULL THEN
        INSERT INTO technician (tech_id, emp_id, team_id, tech_level, max_open_tickets, is_available)
        VALUES (seq_tech.NEXTVAL, p_emp_id, v_team_id, v_level,
                CASE v_level WHEN 'Manager' THEN 20 WHEN 'Junior' THEN 10 ELSE 15 END, 'Y');
      ELSE
        UPDATE technician SET team_id = v_team_id, tech_level = v_level WHERE tech_id = v_tech_id;
      END IF;
    END IF;

    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END update_person;


  PROCEDURE delete_person (
    p_emp_id  IN employee.emp_id%TYPE
  )
  IS
    v_tickets  NUMBER;
    v_loans    NUMBER;
    v_tech_id  technician.tech_id%TYPE;
    v_work     NUMBER := 0;
    v_count    NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_count FROM employee WHERE emp_id = p_emp_id;
    IF v_count = 0 THEN
      RAISE_APPLICATION_ERROR(-20404, 'Employee ' || p_emp_id || ' not found.');
    END IF;

    SELECT COUNT(*) INTO v_tickets FROM ticket           WHERE requester_emp_id = p_emp_id;
    SELECT COUNT(*) INTO v_loans   FROM asset_assignment WHERE emp_id = p_emp_id;
    BEGIN
      SELECT tech_id INTO v_tech_id FROM technician WHERE emp_id = p_emp_id;
      v_work := tech_history(v_tech_id);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN v_tech_id := NULL;
    END;

    -- R26: keep people who appear in any history
    IF v_tickets + v_loans + v_work > 0 THEN
      RAISE_APPLICATION_ERROR(-20408, 'Employee ' || p_emp_id || ' has history (' || v_tickets || ' ticket(s) raised, ' ||
        v_loans || ' device loan(s), ' || v_work || ' technician record(s)). Make them inactive instead.');
    END IF;

    DELETE FROM technician WHERE emp_id = p_emp_id;
    DELETE FROM employee   WHERE emp_id = p_emp_id;   -- trg_employee_bd also checks (rule 14)
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END delete_person;

END pkg_staff;
/

-- -------------------------------------------------------------
-- T7: audit trail for new people and changes to EMPLOYEE
-- -------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_employee_audit
AFTER INSERT OR UPDATE OR DELETE ON employee
FOR EACH ROW
DECLARE
  v_action audit_log.action%TYPE;
  v_detail audit_log.details%TYPE;
BEGIN
  IF INSERTING THEN
    v_action := 'INSERT';
    v_detail := 'New employee: ' || :NEW.first_name || ' ' || :NEW.last_name || ' (' || :NEW.email || ')';
  ELSIF DELETING THEN
    v_action := 'DELETE';
    v_detail := 'Deleted employee: ' || :OLD.first_name || ' ' || :OLD.last_name || ' (' || :OLD.email || ')';
  ELSE
    v_action := 'UPDATE';
    v_detail := 'is_active ' || :OLD.is_active || ' -> ' || :NEW.is_active ||
                ', job_title ' || NVL(:OLD.job_title, '-') || ' -> ' || NVL(:NEW.job_title, '-');
  END IF;

  INSERT INTO audit_log (audit_id, table_name, action, record_id, changed_by, changed_at, details)
  VALUES (seq_audit.NEXTVAL, 'EMPLOYEE', v_action, NVL(:NEW.emp_id, :OLD.emp_id), USER, SYSTIMESTAMP, v_detail);
END;
/

-- Quick check: both objects should be VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('PKG_STAFF', 'TRG_EMPLOYEE_AUDIT')
ORDER BY object_name, object_type;

-- -------------------------------------------------------------
-- Demo tests. These ADD or CHANGE rows, so they are commented out.
-- The easier way is the app: Manager -> People.
-- -------------------------------------------------------------
-- Add an employee (works, prints the new emp_id):
--   SET SERVEROUTPUT ON
--   BEGIN DBMS_OUTPUT.PUT_LINE(pkg_staff.add_person('Test','Person','test.person@starscorp.ca',
--         'Finance','Analyst','Employee')); END;
--   /
-- R21 blocks, same email again                      -> ORA-20403
-- R22 blocks, role 'Technician' with dept 'Finance' -> ORA-20405
-- R23 blocks: EXEC pkg_staff.set_active(1014, 'N'); -- Chloe Martin has an active ticket -> ORA-20406
-- R26 blocks: EXEC pkg_staff.delete_person(1001);   -- Aisha Khan raised tickets -> ORA-20408

-- -------------------------------------------------------------
-- UNDO (only if you want to remove script 07 again)
-- -------------------------------------------------------------
-- DROP TRIGGER trg_employee_audit;
-- DROP PACKAGE pkg_staff;
