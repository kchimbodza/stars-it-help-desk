// Builds the STARS database inside your Oracle Docker container, in one go.
//
// Run:  npm run setup-db
//
// What it does, in order:
//   1. Connects as SYSTEM and creates the user in DB_USER (kc), if it is not there yet.
//   2. Connects as that user and runs sql/G1_01 ... G1_10 in order.
//   3. Prints how many rows each main table has, so you can check it worked.
//
// It reads ORACLE_PWD, DB_USER, DB_PASSWORD and ORACLE_CONTAINER from the .env file.
// The full SQL*Plus output is saved in setup-db.log (passwords are hidden).
// Warning: scripts 01 and 02 drop and re-create the tables, so this RESETS all STARS data.

require("dotenv").config();
const fs = require("fs");
const path = require("path");
const { spawnSync } = require("child_process");

const container = process.env.ORACLE_CONTAINER || "stars-oracle";
const systemPassword = process.env.ORACLE_PWD;
const appUser = process.env.DB_USER || "kc";
const appPassword = process.env.DB_PASSWORD;
const service = "//localhost:1521/FREEPDB1"; // the address inside the container

// Stop early with a clear message if something is missing.
if (!systemPassword || !appPassword) {
  console.error("Please fill in ORACLE_PWD and DB_PASSWORD in the .env file first.");
  process.exit(1);
}
if (/[@"\/]/.test(systemPassword + appPassword)) {
  console.error('Passwords cannot contain @, " or /. They break Oracle connect strings. Please pick other passwords.');
  process.exit(1);
}

// The SQL scripts, in the order they must run.
const sqlFolder = path.join(__dirname, "..", "sql");
const scripts = fs.readdirSync(sqlFolder).filter((name) => /^G1_\d\d_.*\.sql$/.test(name)).sort();

// Step 1: as SYSTEM, create the app user (skipped if it already exists).
const createUser = `
SET SERVEROUTPUT ON
DECLARE
  v_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_count FROM all_users WHERE username = UPPER('${appUser}');
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE USER ${appUser} IDENTIFIED BY "${appPassword}" QUOTA UNLIMITED ON USERS';
    EXECUTE IMMEDIATE 'GRANT CONNECT, RESOURCE, CREATE VIEW, CREATE PROCEDURE, CREATE TRIGGER, CREATE SEQUENCE, CREATE SYNONYM TO ${appUser}';
    DBMS_OUTPUT.PUT_LINE('Created user ${appUser}.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('User ${appUser} already exists. Using it.');
  END IF;
END;
/
-- Script 10 (backups) needs these two. Safe to run again.
GRANT CREATE JOB TO ${appUser};
GRANT READ, WRITE ON DIRECTORY DATA_PUMP_DIR TO ${appUser};
`;

// Step 3: count the rows in the main tables.
const countRows = `
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT 'employee:   ' || COUNT(*) FROM employee;
SELECT 'technician: ' || COUNT(*) FROM technician;
SELECT 'asset:      ' || COUNT(*) FROM asset;
SELECT 'ticket:     ' || COUNT(*) FROM ticket;
SELECT 'resolution: ' || COUNT(*) FROM resolution;
SELECT 'backup job: ' || NVL(MAX(state), 'none yet') FROM user_scheduler_jobs WHERE job_name = 'STARS_BACKUP_JOB';
`;

// Everything we send to SQL*Plus, as one long input.
let input = "SET ECHO OFF\nSET DEFINE OFF\nWHENEVER SQLERROR CONTINUE\n";
input += `CONNECT system/"${systemPassword}"@${service}\n` + createUser;
input += `CONNECT ${appUser}/"${appPassword}"@${service}\n`;
for (const name of scripts) {
  input += `\nPROMPT ===== Running ${name} =====\n`;
  input += cleanForSqlPlus(fs.readFileSync(path.join(sqlFolder, name), "utf8")) + "\n";
}

// SQL Developer accepts a comment after the semicolon, for example:
//   CREATE INDEX idx_emp_name ON employee (last_name, first_name);   -- composite index
// SQL*Plus does not: it joins the next statement onto that line, and both fail.
// So we remove those end-of-line comments before sending the script. The .sql files stay the same.
function cleanForSqlPlus(text) {
  return text
    .split("\n")
    .map((line) => line.replace(/;\s*--.*$/, ";"))
    .join("\n");
}
input += "\nPROMPT ===== Row counts =====\n" + countRows + "\nEXIT\n";

console.log("Running " + scripts.length + " scripts in container " + container + ". This takes about a minute...");
const result = spawnSync("docker", ["exec", "-i", container, "sqlplus", "-s", "/nolog"], {
  input: input,
  encoding: "utf8",
  maxBuffer: 50 * 1024 * 1024,
});

if (result.error) {
  console.error("Could not run docker: " + result.error.message);
  console.error("Is Docker running? Is the container called " + container + "? Check with: docker ps");
  process.exit(1);
}

// Hide the passwords before saving or showing any output.
let output = (result.stdout || "") + (result.stderr || "");
output = output.split(systemPassword).join("*****").split(appPassword).join("*****");
fs.writeFileSync(path.join(__dirname, "..", "setup-db.log"), output);

// Show the important lines: the user step, each script name and the row counts.
const lines = output.split("\n");
const userLine = lines.find((line) => line.includes("user " + appUser) || line.includes("Created user"));
if (userLine) console.log(userLine.trim());
for (const line of lines) {
  if (line.startsWith("===== Running")) console.log("  " + line.replace(/=/g, "").trim());
}
const countsStart = lines.findIndex((line) => line.includes("===== Row counts"));
if (countsStart >= 0) {
  console.log("\nRow counts:");
  lines.slice(countsStart + 1).filter((line) => line.includes(":")).forEach((line) => console.log("  " + line.trim()));
}

// Connection problems mean nothing ran.
if (/ORA-01017|ORA-12514|ORA-12541|ORA-01005/.test(output)) {
  console.error("\nCould not connect to Oracle. Check ORACLE_PWD and DB_PASSWORD in .env, and that the container says (healthy) in docker ps.");
  process.exit(1);
}
console.log("\nDone. Full output is in setup-db.log.");
console.log("Script 06 tests the business rules, so the log has some ORA- errors on purpose.");
