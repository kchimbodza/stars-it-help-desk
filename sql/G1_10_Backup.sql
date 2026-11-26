-- =============================================================
-- STARS - Script 10: Backup and restore (manager backs up the STARS data, now or on a schedule,
--                    and can restore it from a backup)
-- 2 tables (backup_settings, backup_log), 1 sequence (seq_backup),
-- 1 package (pkg_backup), 2 triggers (trg_backup_audit, trg_backup_settings_audit)
-- Run AFTER script 09. Backups are managed from the app: Manager -> Backups.
--
-- How a backup works:
--   Oracle Data Pump (DBMS_DATAPUMP) exports every STARS table, view, package and row
--   into one .dmp file in the DATA_PUMP_DIR folder of the database server.
--   A schedule is a DBMS_SCHEDULER job that runs the same export every day or week.
-- How a restore works:
--   Data Pump import reads one of those files and puts every STARS table back as it was
--   at backup time (TABLE_EXISTS_ACTION = REPLACE). Rows added after the backup are gone.
--   The backup history itself (backup_log, backup_settings) is never restored,
--   so you can always see which backup was restored, and restore a newer one again.
--
-- Before this script, the DBA (SYSTEM) must give the STARS user two permissions.
-- npm run setup-db does this for you:
--   GRANT CREATE JOB TO kc;
--   GRANT READ, WRITE ON DIRECTORY DATA_PUMP_DIR TO kc;
--
-- Running this script again starts the backup history again (it drops its own tables).
-- It does not touch any other STARS table.
-- =============================================================

-- Remove the old schedule and tables from an earlier run of this script, if any.
BEGIN
  DBMS_SCHEDULER.DROP_JOB('STARS_BACKUP_JOB', force => TRUE);
EXCEPTION
  WHEN OTHERS THEN NULL;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE backup_log PURGE';
EXCEPTION
  WHEN OTHERS THEN NULL;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE backup_settings PURGE';
EXCEPTION
  WHEN OTHERS THEN NULL;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE seq_backup';
EXCEPTION
  WHEN OTHERS THEN NULL;
END;
/

-- -------------------------------------------------------------
-- Tables
-- -------------------------------------------------------------
-- One row only: the schedule and how many backups to keep.
CREATE TABLE backup_settings (
  setting_id   NUMBER(1)     DEFAULT 1 CONSTRAINT pk_backup_settings PRIMARY KEY,
  frequency    VARCHAR2(10)  DEFAULT 'Off' NOT NULL,
  run_day      VARCHAR2(3),
  run_hour     NUMBER(2)     DEFAULT 2 NOT NULL,
  time_zone    VARCHAR2(64)  DEFAULT 'UTC' NOT NULL,
  keep_count   NUMBER(2)     DEFAULT 7 NOT NULL,
  CONSTRAINT ck_backup_one_row   CHECK (setting_id = 1),
  CONSTRAINT ck_backup_frequency CHECK (frequency IN ('Off', 'Daily', 'Weekly')),
  CONSTRAINT ck_backup_day       CHECK (run_day IS NULL OR run_day IN ('MON','TUE','WED','THU','FRI','SAT','SUN')),
  CONSTRAINT ck_backup_hour      CHECK (run_hour BETWEEN 0 AND 23),
  CONSTRAINT ck_backup_keep      CHECK (keep_count BETWEEN 1 AND 30)
);

INSERT INTO backup_settings (setting_id) VALUES (1);
COMMIT;

-- One row per backup. Rows are never deleted, so the history stays complete.
CREATE TABLE backup_log (
  backup_id     NUMBER(10)    CONSTRAINT pk_backup_log PRIMARY KEY,
  backup_type   VARCHAR2(10)  NOT NULL,
  -- No foreign key to TECHNICIAN on purpose: a restore drops and re-creates TECHNICIAN.
  requested_by  NUMBER(10),
  restored_from NUMBER(10)    CONSTRAINT fk_backup_restored_from REFERENCES backup_log (backup_id),
  started_at    TIMESTAMP WITH TIME ZONE DEFAULT SYSTIMESTAMP NOT NULL,
  finished_at   TIMESTAMP WITH TIME ZONE,
  status        VARCHAR2(10)  DEFAULT 'Running' NOT NULL,
  file_name     VARCHAR2(100),
  file_bytes    NUMBER(14),
  row_summary   VARCHAR2(400),
  message       VARCHAR2(400),
  CONSTRAINT ck_backup_type   CHECK (backup_type IN ('Manual', 'Scheduled', 'Restore')),
  CONSTRAINT ck_backup_restore CHECK ((backup_type = 'Restore' AND restored_from IS NOT NULL)
                                    OR (backup_type <> 'Restore' AND restored_from IS NULL)),
  CONSTRAINT ck_backup_status CHECK (status IN ('Running', 'Done', 'Failed', 'Removed')),
  CONSTRAINT ck_backup_times  CHECK (finished_at IS NULL OR finished_at >= started_at)
);

CREATE SEQUENCE seq_backup START WITH 1 INCREMENT BY 1 NOCACHE;

-- -------------------------------------------------------------
-- P6: pkg_backup
-- Business rules:
--   R25  Only one backup can run at a time.
--   R26  Keep between 1 and 30 backups (also ck_backup_keep).
--   R27  A schedule is Off, Daily or Weekly, at an hour from 0 to 23. Weekly needs a day.
--   R28  When there are more backups than the keep count, the oldest files are deleted
--        and their rows are marked Removed. The history row stays.
--   R29  "Run the scheduled job now" only works when a schedule is set.
--   R30  Only a finished backup whose file still exists (status Done) can be restored.
--   R31  Nothing else can run during a restore, and no restore starts while a backup runs (same check as R25).
--
-- Important: this package names the STARS tables only inside dynamic SQL (EXECUTE IMMEDIATE).
-- A restore drops and re-creates those tables. If the package depended on them directly,
-- Oracle would have to recompile it while it is running the restore, and both would wait for ever.
-- -------------------------------------------------------------
-- AUTHID CURRENT_USER: the package runs with the caller's roles.
-- Data Pump needs CREATE TABLE (for its work table), which kc has through the RESOURCE role.
-- A normal (definer's rights) package cannot use privileges that come from a role.
CREATE OR REPLACE PACKAGE pkg_backup AUTHID CURRENT_USER AS
  -- Makes a backup now and waits until it is finished. Returns the new backup_id.
  -- p_type is 'Manual' or 'Scheduled'. p_tech_id is the manager (NULL for the scheduler).
  FUNCTION run_backup (
    p_type    IN backup_log.backup_type%TYPE,
    p_tech_id IN backup_log.requested_by%TYPE
  ) RETURN backup_log.backup_id%TYPE;

  -- Called by the DBMS_SCHEDULER job.
  PROCEDURE run_scheduled_backup;

  -- Saves the schedule and keep count, and creates, changes or removes the scheduler job.
  -- p_time_zone is a name like 'America/Toronto', so "02:00" means 2 a.m. for the manager.
  PROCEDURE set_schedule (
    p_frequency IN backup_settings.frequency%TYPE,
    p_day       IN backup_settings.run_day%TYPE,
    p_hour      IN backup_settings.run_hour%TYPE,
    p_keep      IN backup_settings.keep_count%TYPE,
    p_time_zone IN backup_settings.time_zone%TYPE
  );

  -- Starts the scheduler job straight away in the background (for a demo), instead of waiting.
  PROCEDURE run_job_now;

  -- Puts every STARS table back as it was in backup p_backup_id. Waits until finished.
  -- Returns the backup_id of the new 'Restore' row in the history.
  FUNCTION restore_backup (
    p_backup_id IN backup_log.backup_id%TYPE,
    p_tech_id   IN backup_log.requested_by%TYPE
  ) RETURN backup_log.backup_id%TYPE;
END pkg_backup;
/

CREATE OR REPLACE PACKAGE BODY pkg_backup AS

  c_job_name CONSTANT VARCHAR2(30) := 'STARS_BACKUP_JOB';
  c_folder   CONSTANT VARCHAR2(30) := 'DATA_PUMP_DIR';

  -- Deletes a file in the backup folder. A missing file is fine.
  PROCEDURE remove_file (p_file IN VARCHAR2)
  IS
  BEGIN
    UTL_FILE.FREMOVE(c_folder, p_file);
  EXCEPTION
    WHEN OTHERS THEN NULL;
  END remove_file;

  -- R28: keep only the newest keep_count backups.
  PROCEDURE remove_old_backups
  IS
    v_keep backup_settings.keep_count%TYPE;
    v_seen NUMBER := 0;
  BEGIN
    SELECT keep_count INTO v_keep FROM backup_settings WHERE setting_id = 1;

    FOR old IN (SELECT backup_id, file_name FROM backup_log
                WHERE status = 'Done' AND backup_type <> 'Restore' ORDER BY started_at DESC, backup_id DESC) LOOP
      v_seen := v_seen + 1;
      IF v_seen > v_keep THEN
        remove_file(old.file_name);
        remove_file(REPLACE(old.file_name, '.dmp', '.log'));
        UPDATE backup_log
        SET    status = 'Removed',
               message = 'File deleted: the keep count is ' || v_keep
        WHERE  backup_id = old.backup_id;
      END IF;
    END LOOP;
    COMMIT;
  END remove_old_backups;

  -- How many rows the main tables have, so each backup shows what it holds.
  -- (Dynamic SQL, see the note above the package.)
  FUNCTION count_rows (p_table IN VARCHAR2) RETURN NUMBER
  IS
    v_count NUMBER;
  BEGIN
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ' || DBMS_ASSERT.SIMPLE_SQL_NAME(p_table) INTO v_count;
    RETURN v_count;
  END count_rows;

  FUNCTION row_summary RETURN VARCHAR2
  IS
  BEGIN
    RETURN count_rows('employee') || ' employees, ' || count_rows('technician') || ' technicians, '
        || count_rows('asset') || ' assets, ' || count_rows('ticket') || ' tickets, '
        || count_rows('resolution') || ' resolutions';
  END row_summary;

  -- R25 / R31: stop if a backup or restore is already running.
  PROCEDURE check_nothing_running
  IS
    v_running NUMBER;
  BEGIN
    -- A job that started more than 30 minutes ago and never finished has stopped.
    UPDATE backup_log
    SET    status = 'Failed', finished_at = SYSTIMESTAMP, message = 'Stopped: no answer after 30 minutes'
    WHERE  status = 'Running' AND started_at < SYSTIMESTAMP - INTERVAL '30' MINUTE;
    COMMIT;

    SELECT COUNT(*) INTO v_running FROM backup_log WHERE status = 'Running';
    IF v_running > 0 THEN
      RAISE_APPLICATION_ERROR(-20501, 'A backup or restore is already running. Wait for it to finish, then try again.');
    END IF;
  END check_nothing_running;

  FUNCTION run_backup (
    p_type    IN backup_log.backup_type%TYPE,
    p_tech_id IN backup_log.requested_by%TYPE
  ) RETURN backup_log.backup_id%TYPE
  IS
    v_id      backup_log.backup_id%TYPE;
    v_file    VARCHAR2(100);
    v_handle  NUMBER;
    v_state   VARCHAR2(30);
    v_exists  BOOLEAN;
    v_bytes   NUMBER;
    v_block   NUMBER;
    v_error   VARCHAR2(400);
    v_summary backup_log.row_summary%TYPE;
  BEGIN
    -- R25: one at a time.
    check_nothing_running;

    -- Write the "Running" row first, so the app can show it while Data Pump works.
    v_id   := seq_backup.NEXTVAL;
    v_file := 'stars_' || TO_CHAR(SYSTIMESTAMP, 'YYYYMMDD_HH24MISS') || '_' || v_id || '.dmp';
    v_summary := row_summary;
    INSERT INTO backup_log (backup_id, backup_type, requested_by, file_name, row_summary)
    VALUES (v_id, p_type, p_tech_id, v_file, v_summary);
    COMMIT;

    BEGIN
      -- Data Pump: export this schema (all STARS objects and rows) into one file.
      v_handle := DBMS_DATAPUMP.OPEN(operation => 'EXPORT', job_mode => 'SCHEMA',
                                     job_name => 'STARS_BACKUP_' || v_id);
      DBMS_DATAPUMP.ADD_FILE(v_handle, v_file, c_folder);
      DBMS_DATAPUMP.ADD_FILE(v_handle, REPLACE(v_file, '.dmp', '.log'), c_folder,
                             filetype => DBMS_DATAPUMP.KU$_FILE_TYPE_LOG_FILE);
      DBMS_DATAPUMP.METADATA_FILTER(v_handle, 'SCHEMA_EXPR', 'IN (''' || USER || ''')');
      -- Skip optimizer statistics: Oracle can gather them again after a restore, and the backup is much faster.
      DBMS_DATAPUMP.METADATA_FILTER(v_handle, 'EXCLUDE_PATH_EXPR', 'IN (''STATISTICS'')');
      DBMS_DATAPUMP.START_JOB(v_handle);
      DBMS_DATAPUMP.WAIT_FOR_JOB(v_handle, v_state);

      IF v_state <> 'COMPLETED' THEN
        RAISE_APPLICATION_ERROR(-20505, 'Data Pump stopped with state ' || v_state);
      END IF;

      UTL_FILE.FGETATTR(c_folder, v_file, v_exists, v_bytes, v_block);
      UPDATE backup_log
      SET    status = 'Done', finished_at = SYSTIMESTAMP, file_bytes = v_bytes, message = 'Data Pump export completed'
      WHERE  backup_id = v_id;
      COMMIT;
    EXCEPTION
      WHEN OTHERS THEN
        v_error := SUBSTR(SQLERRM, 1, 400);
        BEGIN
          DBMS_DATAPUMP.DETACH(v_handle);
        EXCEPTION
          WHEN OTHERS THEN NULL;
        END;
        UPDATE backup_log
        SET    status = 'Failed', finished_at = SYSTIMESTAMP, message = v_error
        WHERE  backup_id = v_id;
        COMMIT;
        RETURN v_id;
    END;

    remove_old_backups;
    RETURN v_id;
  END run_backup;

  PROCEDURE run_scheduled_backup
  IS
    v_id backup_log.backup_id%TYPE;
  BEGIN
    v_id := run_backup('Scheduled', NULL);
  END run_scheduled_backup;

  PROCEDURE set_schedule (
    p_frequency IN backup_settings.frequency%TYPE,
    p_day       IN backup_settings.run_day%TYPE,
    p_hour      IN backup_settings.run_hour%TYPE,
    p_keep      IN backup_settings.keep_count%TYPE,
    p_time_zone IN backup_settings.time_zone%TYPE
  )
  IS
    v_day      backup_settings.run_day%TYPE := UPPER(TRIM(p_day));
    v_zone     backup_settings.time_zone%TYPE := NVL(TRIM(p_time_zone), 'UTC');
    v_test     TIMESTAMP WITH TIME ZONE;
    v_interval VARCHAR2(200);
  BEGIN
    -- R26
    IF p_keep IS NULL OR p_keep NOT BETWEEN 1 AND 30 THEN
      RAISE_APPLICATION_ERROR(-20502, 'Keep between 1 and 30 backups.');
    END IF;
    -- R27
    IF p_frequency NOT IN ('Off', 'Daily', 'Weekly') OR p_hour IS NULL OR p_hour NOT BETWEEN 0 AND 23 THEN
      RAISE_APPLICATION_ERROR(-20503, 'A schedule is Off, Daily or Weekly, at an hour from 0 to 23.');
    END IF;
    IF p_frequency = 'Weekly' AND (v_day IS NULL OR v_day NOT IN ('MON','TUE','WED','THU','FRI','SAT','SUN')) THEN
      RAISE_APPLICATION_ERROR(-20503, 'A weekly backup needs a day, for example SUN.');
    END IF;
    IF p_frequency <> 'Weekly' THEN
      v_day := NULL;
    END IF;

    -- An unknown time zone name falls back to UTC.
    BEGIN
      v_test := SYSTIMESTAMP AT TIME ZONE v_zone;
    EXCEPTION
      WHEN OTHERS THEN v_zone := 'UTC';
    END;

    UPDATE backup_settings
    SET    frequency = p_frequency, run_day = v_day, run_hour = p_hour, keep_count = p_keep, time_zone = v_zone
    WHERE  setting_id = 1;
    COMMIT;

    -- Replace the scheduler job with one that matches the new settings.
    BEGIN
      DBMS_SCHEDULER.DROP_JOB(c_job_name, force => TRUE);
    EXCEPTION
      WHEN OTHERS THEN NULL;
    END;

    IF p_frequency <> 'Off' THEN
      v_interval := 'FREQ=' || UPPER(p_frequency)
                 || CASE WHEN v_day IS NOT NULL THEN ';BYDAY=' || v_day END
                 || ';BYHOUR=' || p_hour || ';BYMINUTE=0;BYSECOND=0';
      DBMS_SCHEDULER.CREATE_JOB(
        job_name        => c_job_name,
        job_type        => 'PLSQL_BLOCK',
        job_action      => 'BEGIN pkg_backup.run_scheduled_backup; END;',
        start_date      => SYSTIMESTAMP AT TIME ZONE v_zone,
        repeat_interval => v_interval,
        enabled         => TRUE,
        comments        => 'STARS backup (pkg_backup). Change it from the app: Manager -> Backups.');
    END IF;

    -- R28 right away, in case the keep count went down.
    remove_old_backups;
  END set_schedule;

  PROCEDURE run_job_now
  IS
    v_jobs NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_jobs FROM user_scheduler_jobs WHERE job_name = c_job_name;
    -- R29
    IF v_jobs = 0 THEN
      RAISE_APPLICATION_ERROR(-20504, 'There is no schedule yet. Choose Daily or Weekly and save it first.');
    END IF;
    -- use_current_session => FALSE: the scheduler runs it in the background, like a real night run.
    DBMS_SCHEDULER.RUN_JOB(c_job_name, use_current_session => FALSE);
  END run_job_now;

  FUNCTION restore_backup (
    p_backup_id IN backup_log.backup_id%TYPE,
    p_tech_id   IN backup_log.requested_by%TYPE
  ) RETURN backup_log.backup_id%TYPE
  IS
    v_source  backup_log%ROWTYPE;
    v_id      backup_log.backup_id%TYPE;
    v_handle  NUMBER;
    v_state   VARCHAR2(30);
    v_error   VARCHAR2(400);
    v_summary backup_log.row_summary%TYPE;
  BEGIN
    -- R30: the backup must exist, be a real backup, and still have its file.
    BEGIN
      SELECT * INTO v_source FROM backup_log WHERE backup_id = p_backup_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20506, 'Backup ' || p_backup_id || ' not found.');
    END;
    IF v_source.backup_type = 'Restore' THEN
      RAISE_APPLICATION_ERROR(-20506, 'Row ' || p_backup_id || ' is a restore, not a backup. Choose a backup to restore.');
    END IF;
    IF v_source.status <> 'Done' THEN
      RAISE_APPLICATION_ERROR(-20506, 'Backup ' || p_backup_id || ' cannot be restored: its status is '
        || v_source.status || '. Only a Done backup still has its file.');
    END IF;

    -- R31
    check_nothing_running;

    v_id := seq_backup.NEXTVAL;
    v_summary := 'Before: ' || row_summary;
    INSERT INTO backup_log (backup_id, backup_type, requested_by, restored_from, file_name, row_summary)
    VALUES (v_id, 'Restore', p_tech_id, p_backup_id, v_source.file_name, v_summary);
    COMMIT;

    BEGIN
      -- Data Pump import: every STARS table (with its rows, keys, indexes and triggers) from the file.
      v_handle := DBMS_DATAPUMP.OPEN(operation => 'IMPORT', job_mode => 'SCHEMA',
                                     job_name => 'STARS_RESTORE_' || v_id);
      DBMS_DATAPUMP.ADD_FILE(v_handle, v_source.file_name, c_folder);
      DBMS_DATAPUMP.ADD_FILE(v_handle, 'restore_' || v_id || '_' || REPLACE(v_source.file_name, '.dmp', '.log'), c_folder,
                             filetype => DBMS_DATAPUMP.KU$_FILE_TYPE_LOG_FILE);
      DBMS_DATAPUMP.METADATA_FILTER(v_handle, 'SCHEMA_EXPR', 'IN (''' || USER || ''')');
      -- Tables only. Views, packages and sequences stay as they are now.
      DBMS_DATAPUMP.METADATA_FILTER(v_handle, 'INCLUDE_PATH_EXPR', 'IN (''TABLE'')');
      -- Never restore the backup history itself.
      DBMS_DATAPUMP.METADATA_FILTER(v_handle, 'NAME_EXPR', 'NOT IN (''BACKUP_LOG'', ''BACKUP_SETTINGS'')', 'TABLE');
      -- Drop each table and create it again from the file.
      DBMS_DATAPUMP.SET_PARAMETER(v_handle, 'TABLE_EXISTS_ACTION', 'REPLACE');
      DBMS_DATAPUMP.START_JOB(v_handle);
      DBMS_DATAPUMP.WAIT_FOR_JOB(v_handle, v_state);

      IF v_state <> 'COMPLETED' THEN
        RAISE_APPLICATION_ERROR(-20505, 'Data Pump stopped with state ' || v_state);
      END IF;

      -- Views and packages that use the tables became invalid. Compile them again now.
      DBMS_UTILITY.COMPILE_SCHEMA(schema => USER, compile_all => FALSE);

      v_summary := row_summary;
      UPDATE backup_log
      SET    status = 'Done', finished_at = SYSTIMESTAMP,
             message = 'Restored backup #' || p_backup_id || '. After: ' || v_summary
      WHERE  backup_id = v_id;
      COMMIT;

      -- AUDIT_LOG was restored too, so write this restore into it now (dynamic SQL, see the note above).
      EXECUTE IMMEDIATE
        'INSERT INTO audit_log (audit_id, table_name, action, record_id, changed_by, changed_at, details)
         VALUES (seq_audit.NEXTVAL, ''BACKUP_LOG'', ''INSERT'', :id, USER, SYSTIMESTAMP, :details)'
        USING v_id, 'Restored all STARS tables from backup #' || p_backup_id || ' (' || v_source.file_name || ')';
      COMMIT;
    EXCEPTION
      WHEN OTHERS THEN
        v_error := SUBSTR(SQLERRM, 1, 400);
        BEGIN
          DBMS_DATAPUMP.DETACH(v_handle);
        EXCEPTION
          WHEN OTHERS THEN NULL;
        END;
        UPDATE backup_log
        SET    status = 'Failed', finished_at = SYSTIMESTAMP, message = v_error
        WHERE  backup_id = v_id;
        COMMIT;
    END;

    RETURN v_id;
  END restore_backup;

END pkg_backup;
/

-- -------------------------------------------------------------
-- T9: audit trail for every backup and every schedule change
-- -------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_backup_audit
AFTER INSERT ON backup_log
FOR EACH ROW
BEGIN
  INSERT INTO audit_log (audit_id, table_name, action, record_id, changed_by, changed_at, details)
  VALUES (seq_audit.NEXTVAL, 'BACKUP_LOG', 'INSERT', :NEW.backup_id, USER, SYSTIMESTAMP,
          :NEW.backup_type || ' backup started: ' || :NEW.file_name);
END;
/

CREATE OR REPLACE TRIGGER trg_backup_settings_audit
AFTER UPDATE ON backup_settings
FOR EACH ROW
BEGIN
  INSERT INTO audit_log (audit_id, table_name, action, record_id, changed_by, changed_at, details)
  VALUES (seq_audit.NEXTVAL, 'BACKUP_SETTINGS', 'UPDATE', :NEW.setting_id, USER, SYSTIMESTAMP,
          'Schedule: ' || :NEW.frequency || ' ' || :NEW.run_day || ' at ' || :NEW.run_hour || ':00 '
          || :NEW.time_zone || ', keep ' || :NEW.keep_count);
END;
/

-- Quick check: all objects should be VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('PKG_BACKUP', 'TRG_BACKUP_AUDIT', 'TRG_BACKUP_SETTINGS_AUDIT', 'BACKUP_LOG', 'BACKUP_SETTINGS')
ORDER BY object_name, object_type;

-- -------------------------------------------------------------
-- Demo tests. These make backup files, so they are commented out. The app is easier: Manager -> Backups.
-- -------------------------------------------------------------
-- Back up now:      VARIABLE id NUMBER
--                   EXEC :id := pkg_backup.run_backup('Manual', 511);
-- Daily at 02:00:   EXEC pkg_backup.set_schedule('Daily', NULL, 2, 7, 'America/Toronto');
-- R27 blocks:       EXEC pkg_backup.set_schedule('Weekly', NULL, 2, 7, 'UTC');
-- R26 blocks:       EXEC pkg_backup.set_schedule('Daily', NULL, 2, 50, 'UTC');
-- See the job:      SELECT job_name, repeat_interval, next_run_date FROM user_scheduler_jobs;
-- Restore:         VARIABLE r NUMBER
--                   EXEC :r := pkg_backup.restore_backup(1, 511);
-- R30 blocks:       restore a backup whose status is Removed -> ORA-20506
-- A DBA can also restore a copy beside the live data, from inside the container:
--   impdp system@//localhost:1521/FREEPDB1 directory=DATA_PUMP_DIR dumpfile=<file>.dmp remap_schema=KC:KC_RESTORE

-- -------------------------------------------------------------
-- UNDO (only if you want to remove script 10 again)
-- -------------------------------------------------------------
-- EXEC DBMS_SCHEDULER.DROP_JOB('STARS_BACKUP_JOB', force => TRUE);
-- DROP TRIGGER trg_backup_settings_audit;
-- DROP TRIGGER trg_backup_audit;
-- DROP PACKAGE pkg_backup;
-- DROP TABLE backup_log PURGE;
-- DROP TABLE backup_settings PURGE;
-- DROP SEQUENCE seq_backup;
