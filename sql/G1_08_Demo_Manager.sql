-- =============================================================
-- STARS - Script 08: Add a demo manager account (optional)
-- Run AFTER script 07. It uses pkg_staff.add_person, so every rule is checked.
-- Run it only once. A second run stops with ORA-20403 (email already used).
--
-- The sign-in page has a quick button for this account.
-- You can add more people in the app: Manager -> People -> Add a person.
-- =============================================================

SET SERVEROUTPUT ON

DECLARE
  v_emp_id employee.emp_id%TYPE;
BEGIN
  v_emp_id := pkg_staff.add_person(
    p_first_name => 'Kudzayi',
    p_last_name  => 'Chimbodza',
    p_email      => 'kudzayi.chimbodza@starscorp.ca',
    p_dept_name  => 'Information Technology',
    p_job_title  => 'Service Desk Manager',
    p_role       => 'Manager',
    p_team_name  => 'Service Desk');
  DBMS_OUTPUT.PUT_LINE('Added the demo manager (emp_id ' || v_emp_id || ')');
END;
/
