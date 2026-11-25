-- =============================================================
-- STARS - Service Ticket Asset Resolution System
-- Script 01: Create tables and constraints
-- DAMG 6210 Fall 2026 - Group 1
-- Run order: 01 -> 02 -> 03 -> 04 -> 05 -> 06
-- =============================================================

-- Drop old tables so this script can be run again
BEGIN
  FOR t IN (SELECT table_name FROM user_tables
            WHERE table_name IN ('AUDIT_LOG','RESOLUTION','TICKET_UPDATE','TICKET_ASSIGNMENT',
                                 'TICKET','ASSET_ASSIGNMENT','ASSET','TECHNICIAN','EMPLOYEE',
                                 'TICKET_STATUS','PRIORITY','CATEGORY','ASSET_TYPE','VENDOR',
                                 'SUPPORT_TEAM','DEPARTMENT'))
  LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
  END LOOP;
END;
/

-- ---------- Lookup / reference tables ----------

CREATE TABLE department (
  dept_id      NUMBER(10)    CONSTRAINT pk_department PRIMARY KEY,
  dept_name    VARCHAR2(100) NOT NULL,
  cost_center  VARCHAR2(20),
  phone        VARCHAR2(20),
  CONSTRAINT uq_dept_name UNIQUE (dept_name),
  CONSTRAINT uq_dept_cost UNIQUE (cost_center)
);

CREATE TABLE support_team (
  team_id     NUMBER(10)   CONSTRAINT pk_support_team PRIMARY KEY,
  team_name   VARCHAR2(80) NOT NULL,
  tier        NUMBER(1)    NOT NULL,
  team_email  VARCHAR2(100),
  CONSTRAINT uq_team_name UNIQUE (team_name),
  CONSTRAINT ck_team_tier CHECK (tier BETWEEN 1 AND 3)
);

CREATE TABLE vendor (
  vendor_id      NUMBER(10)    CONSTRAINT pk_vendor PRIMARY KEY,
  vendor_name    VARCHAR2(100) NOT NULL,
  contact_name   VARCHAR2(100),
  contact_email  VARCHAR2(100),
  contact_phone  VARCHAR2(20),
  support_url    VARCHAR2(200),
  CONSTRAINT uq_vendor_name  UNIQUE (vendor_name),
  CONSTRAINT ck_vendor_email CHECK (contact_email LIKE '%_@_%._%')
);

CREATE TABLE asset_type (
  asset_type_id         NUMBER(10)   CONSTRAINT pk_asset_type PRIMARY KEY,
  type_name             VARCHAR2(50) NOT NULL,
  expected_life_months  NUMBER(3),
  CONSTRAINT uq_type_name UNIQUE (type_name),
  CONSTRAINT ck_type_life CHECK (expected_life_months > 0)
);

CREATE TABLE category (
  category_id    NUMBER(10)   CONSTRAINT pk_category PRIMARY KEY,
  team_id        NUMBER(10)   NOT NULL,
  category_name  VARCHAR2(50) NOT NULL,
  description    VARCHAR2(255),
  CONSTRAINT uq_category_name UNIQUE (category_name),
  CONSTRAINT fk_category_team FOREIGN KEY (team_id) REFERENCES support_team (team_id)
);

CREATE TABLE priority (
  priority_id       NUMBER(10)   CONSTRAINT pk_priority PRIMARY KEY,
  priority_name     VARCHAR2(20) NOT NULL,
  response_hours    NUMBER(4)    NOT NULL,
  resolution_hours  NUMBER(4)    NOT NULL,
  CONSTRAINT uq_priority_name   UNIQUE (priority_name),
  CONSTRAINT ck_priority_resp   CHECK (response_hours > 0),
  CONSTRAINT ck_priority_resol  CHECK (resolution_hours >= response_hours)
);

CREATE TABLE ticket_status (
  status_id        NUMBER(10)   CONSTRAINT pk_ticket_status PRIMARY KEY,
  status_name      VARCHAR2(20) NOT NULL,
  is_closed_state  CHAR(1)      NOT NULL,
  sort_order       NUMBER(2)    NOT NULL,
  CONSTRAINT uq_status_name  UNIQUE (status_name),
  CONSTRAINT uq_status_order UNIQUE (sort_order),
  CONSTRAINT ck_status_closed CHECK (is_closed_state IN ('Y','N'))
);

-- ---------- People ----------

CREATE TABLE employee (
  emp_id      NUMBER(10)    CONSTRAINT pk_employee PRIMARY KEY,
  dept_id     NUMBER(10)    NOT NULL,
  first_name  VARCHAR2(50)  NOT NULL,
  last_name   VARCHAR2(50)  NOT NULL,
  email       VARCHAR2(100) NOT NULL,
  phone       VARCHAR2(20),
  job_title   VARCHAR2(80),
  hire_date   DATE          NOT NULL,
  is_active   CHAR(1)       DEFAULT 'Y' NOT NULL,
  CONSTRAINT uq_emp_email  UNIQUE (email),
  CONSTRAINT ck_emp_email  CHECK (email LIKE '%_@_%._%'),
  CONSTRAINT ck_emp_active CHECK (is_active IN ('Y','N')),
  CONSTRAINT fk_emp_dept   FOREIGN KEY (dept_id) REFERENCES department (dept_id)
);

CREATE TABLE technician (
  tech_id           NUMBER(10)   CONSTRAINT pk_technician PRIMARY KEY,
  emp_id            NUMBER(10)   NOT NULL,
  team_id           NUMBER(10)   NOT NULL,
  tech_level        VARCHAR2(20) NOT NULL,
  max_open_tickets  NUMBER(3)    DEFAULT 15,
  is_available      CHAR(1)      DEFAULT 'Y' NOT NULL,
  CONSTRAINT uq_tech_emp     UNIQUE (emp_id),
  CONSTRAINT ck_tech_level   CHECK (tech_level IN ('Junior','Intermediate','Senior','Manager')),
  CONSTRAINT ck_tech_max     CHECK (max_open_tickets > 0),
  CONSTRAINT ck_tech_avail   CHECK (is_available IN ('Y','N')),
  CONSTRAINT fk_tech_emp     FOREIGN KEY (emp_id)  REFERENCES employee (emp_id),
  CONSTRAINT fk_tech_team    FOREIGN KEY (team_id) REFERENCES support_team (team_id)
);

-- ---------- Assets ----------

CREATE TABLE asset (
  asset_id           NUMBER(10)    CONSTRAINT pk_asset PRIMARY KEY,
  asset_type_id      NUMBER(10)    NOT NULL,
  vendor_id          NUMBER(10)    NOT NULL,
  asset_tag          VARCHAR2(20)  NOT NULL,
  serial_no          VARCHAR2(50)  NOT NULL,
  model              VARCHAR2(80),
  purchase_date      DATE,
  purchase_cost      NUMBER(10,2),
  warranty_end_date  DATE,
  asset_status       VARCHAR2(20)  DEFAULT 'In Stock' NOT NULL,
  CONSTRAINT uq_asset_tag      UNIQUE (asset_tag),
  CONSTRAINT uq_asset_serial   UNIQUE (serial_no),
  CONSTRAINT ck_asset_cost     CHECK (purchase_cost >= 0),
  CONSTRAINT ck_asset_warranty CHECK (warranty_end_date >= purchase_date),
  CONSTRAINT ck_asset_status   CHECK (asset_status IN ('In Stock','Assigned','In Repair','Retired')),
  CONSTRAINT fk_asset_type     FOREIGN KEY (asset_type_id) REFERENCES asset_type (asset_type_id),
  CONSTRAINT fk_asset_vendor   FOREIGN KEY (vendor_id)     REFERENCES vendor (vendor_id)
);

CREATE TABLE asset_assignment (
  assignment_id    NUMBER(10)    CONSTRAINT pk_asset_assignment PRIMARY KEY,
  asset_id         NUMBER(10)    NOT NULL,
  emp_id           NUMBER(10)    NOT NULL,
  assigned_date    DATE          NOT NULL,
  returned_date    DATE,
  condition_notes  VARCHAR2(255),
  CONSTRAINT fk_aa_asset FOREIGN KEY (asset_id) REFERENCES asset (asset_id),
  CONSTRAINT fk_aa_emp   FOREIGN KEY (emp_id)   REFERENCES employee (emp_id),
  CONSTRAINT ck_aa_return CHECK (returned_date >= assigned_date)
);

-- ---------- Tickets ----------

CREATE TABLE ticket (
  ticket_id           NUMBER(10)     CONSTRAINT pk_ticket PRIMARY KEY,
  requester_emp_id    NUMBER(10)     NOT NULL,
  asset_id            NUMBER(10),
  category_id         NUMBER(10)     NOT NULL,
  priority_id         NUMBER(10)     NOT NULL,
  status_id           NUMBER(10)     NOT NULL,
  title               VARCHAR2(150)  NOT NULL,
  description         VARCHAR2(4000) NOT NULL,
  original_ticket_id  NUMBER(10),
  channel             VARCHAR2(20)   NOT NULL,
  created_at          TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  due_at              TIMESTAMP,
  closed_at           TIMESTAMP,
  CONSTRAINT ck_ticket_channel  CHECK (channel IN ('Email','Phone','Portal','Walk-in')),
  CONSTRAINT ck_ticket_closed   CHECK (closed_at >= created_at),
  CONSTRAINT ck_ticket_not_self CHECK (original_ticket_id <> ticket_id),
  CONSTRAINT fk_ticket_requester FOREIGN KEY (requester_emp_id) REFERENCES employee (emp_id),
  CONSTRAINT fk_ticket_asset     FOREIGN KEY (asset_id)    REFERENCES asset (asset_id) ON DELETE SET NULL,
  CONSTRAINT fk_ticket_category  FOREIGN KEY (category_id) REFERENCES category (category_id),
  CONSTRAINT fk_ticket_priority  FOREIGN KEY (priority_id) REFERENCES priority (priority_id),
  CONSTRAINT fk_ticket_status    FOREIGN KEY (status_id)   REFERENCES ticket_status (status_id),
  CONSTRAINT fk_ticket_original  FOREIGN KEY (original_ticket_id) REFERENCES ticket (ticket_id) ON DELETE SET NULL
);

CREATE TABLE ticket_assignment (
  assignment_id    NUMBER(10)    CONSTRAINT pk_ticket_assignment PRIMARY KEY,
  ticket_id        NUMBER(10)    NOT NULL,
  tech_id          NUMBER(10)    NOT NULL,
  assigned_at      TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  unassigned_at    TIMESTAMP,
  assignment_note  VARCHAR2(255),
  CONSTRAINT ck_ta_dates  CHECK (unassigned_at >= assigned_at),
  CONSTRAINT fk_ta_ticket FOREIGN KEY (ticket_id) REFERENCES ticket (ticket_id),
  CONSTRAINT fk_ta_tech   FOREIGN KEY (tech_id)   REFERENCES technician (tech_id)
);

CREATE TABLE ticket_update (
  update_id    NUMBER(10)     CONSTRAINT pk_ticket_update PRIMARY KEY,
  ticket_id    NUMBER(10)     NOT NULL,
  tech_id      NUMBER(10)     NOT NULL,
  update_type  VARCHAR2(20)   NOT NULL,
  old_value    VARCHAR2(50),
  new_value    VARCHAR2(50),
  update_text  VARCHAR2(4000),
  is_internal  CHAR(1)        DEFAULT 'N' NOT NULL,
  created_at   TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_tu_type     CHECK (update_type IN ('Status','Priority','Category','Note')),
  CONSTRAINT ck_tu_internal CHECK (is_internal IN ('Y','N')),
  CONSTRAINT ck_tu_note     CHECK (update_type <> 'Note' OR update_text IS NOT NULL),
  CONSTRAINT ck_tu_change   CHECK (update_type = 'Note' OR new_value IS NOT NULL),
  CONSTRAINT fk_tu_ticket   FOREIGN KEY (ticket_id) REFERENCES ticket (ticket_id),
  CONSTRAINT fk_tu_tech     FOREIGN KEY (tech_id)   REFERENCES technician (tech_id)
);

CREATE TABLE resolution (
  resolution_id     NUMBER(10)     CONSTRAINT pk_resolution PRIMARY KEY,
  ticket_id         NUMBER(10)     NOT NULL,
  tech_id           NUMBER(10)     NOT NULL,
  resolution_code   VARCHAR2(30)   NOT NULL,
  root_cause        VARCHAR2(255),
  resolution_notes  VARCHAR2(4000) NOT NULL,
  resolved_at       TIMESTAMP      NOT NULL,
  CONSTRAINT fk_res_ticket FOREIGN KEY (ticket_id) REFERENCES ticket (ticket_id),
  CONSTRAINT uq_resolution_ticket UNIQUE (ticket_id),
  CONSTRAINT fk_res_tech  FOREIGN KEY (tech_id) REFERENCES technician (tech_id),
  CONSTRAINT ck_res_code  CHECK (resolution_code IN ('Fixed','Replaced','Workaround','User Training','No Fault Found'))
);

-- ---------- Audit / log table (filled by triggers in script 04) ----------

CREATE TABLE audit_log (
  audit_id    NUMBER(10)    CONSTRAINT pk_audit_log PRIMARY KEY,
  table_name  VARCHAR2(30)  NOT NULL,
  action      VARCHAR2(10)  NOT NULL,
  record_id   NUMBER(10),
  changed_by  VARCHAR2(128) DEFAULT USER NOT NULL,
  changed_at  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  details     VARCHAR2(400),
  CONSTRAINT ck_audit_action CHECK (action IN ('INSERT','UPDATE','DELETE'))
);

-- Quick check: should list 16 tables
SELECT table_name FROM user_tables
WHERE table_name IN ('AUDIT_LOG','RESOLUTION','TICKET_UPDATE','TICKET_ASSIGNMENT','TICKET',
                     'ASSET_ASSIGNMENT','ASSET','TECHNICIAN','EMPLOYEE','TICKET_STATUS','PRIORITY',
                     'CATEGORY','ASSET_TYPE','VENDOR','SUPPORT_TEAM','DEPARTMENT')
ORDER BY table_name;
