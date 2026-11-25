-- =============================================================
-- STARS - Script 03: Sample data
-- Uses the sequences from script 02. Ticket times are set relative to
-- "now" (SYSTIMESTAMP) so the SLA demo always shows a mix of results.
-- If this script fails half way, run 01, 02 and 03 again.
-- =============================================================
SET DEFINE OFF;

-- ---------- Lookup / reference tables ----------

-- DEPARTMENT (10 rows) -> ids 10, 20 ... 100
INSERT INTO department VALUES (seq_dept.NEXTVAL, 'Finance',                  'CC-100',  '705-555-0110');
INSERT INTO department VALUES (seq_dept.NEXTVAL, 'Human Resources',          'CC-200',  '705-555-0120');
INSERT INTO department VALUES (seq_dept.NEXTVAL, 'Sales',                    'CC-300',  '705-555-0130');
INSERT INTO department VALUES (seq_dept.NEXTVAL, 'Marketing',                'CC-400',  '705-555-0140');
INSERT INTO department VALUES (seq_dept.NEXTVAL, 'Operations',               'CC-500',  '705-555-0150');
INSERT INTO department VALUES (seq_dept.NEXTVAL, 'Legal',                    'CC-600',  '705-555-0160');
INSERT INTO department VALUES (seq_dept.NEXTVAL, 'Customer Service',         'CC-700',  '705-555-0170');
INSERT INTO department VALUES (seq_dept.NEXTVAL, 'Information Technology',   'CC-800',  '705-555-0180');
INSERT INTO department VALUES (seq_dept.NEXTVAL, 'Procurement',              'CC-900',  '705-555-0190');
INSERT INTO department VALUES (seq_dept.NEXTVAL, 'Research and Development', 'CC-1000', '705-555-0200');

-- SUPPORT_TEAM (5 rows) -> ids 1-5
INSERT INTO support_team VALUES (seq_team.NEXTVAL, 'Service Desk',        1, 'servicedesk@starscorp.ca');
INSERT INTO support_team VALUES (seq_team.NEXTVAL, 'Desktop Support',     2, 'desktop@starscorp.ca');
INSERT INTO support_team VALUES (seq_team.NEXTVAL, 'Network Team',        2, 'network@starscorp.ca');
INSERT INTO support_team VALUES (seq_team.NEXTVAL, 'Identity and Access', 2, 'access@starscorp.ca');
INSERT INTO support_team VALUES (seq_team.NEXTVAL, 'Infrastructure',      3, 'infra@starscorp.ca');

-- VENDOR (10 rows) -> ids 201-210
INSERT INTO vendor VALUES (seq_vendor.NEXTVAL, 'Dell',      'Mark Evans',    'mark.evans@dell-partner.ca',     '1-800-555-0201', 'https://www.dell.com/support');
INSERT INTO vendor VALUES (seq_vendor.NEXTVAL, 'Lenovo',    'Anita Shah',    'anita.shah@lenovo-partner.ca',   '1-800-555-0202', 'https://support.lenovo.com');
INSERT INTO vendor VALUES (seq_vendor.NEXTVAL, 'HP',        'Brian Cole',    'brian.cole@hp-partner.ca',       '1-800-555-0203', 'https://support.hp.com');
INSERT INTO vendor VALUES (seq_vendor.NEXTVAL, 'Apple',     'Nicole Fraser', 'nicole.fraser@apple-partner.ca', '1-800-555-0204', 'https://support.apple.com');
INSERT INTO vendor VALUES (seq_vendor.NEXTVAL, 'Cisco',     'Victor Lam',    'victor.lam@cisco-partner.ca',    '1-800-555-0205', 'https://www.cisco.com/support');
INSERT INTO vendor VALUES (seq_vendor.NEXTVAL, 'Logitech',  'Emma Dubois',   'emma.dubois@logi-partner.ca',    '1-800-555-0206', 'https://support.logi.com');
INSERT INTO vendor VALUES (seq_vendor.NEXTVAL, 'Samsung',   'Jin Park',      'jin.park@samsung-partner.ca',    '1-800-555-0207', 'https://www.samsung.com/ca/support');
INSERT INTO vendor VALUES (seq_vendor.NEXTVAL, 'Microsoft', 'Owen Price',    'owen.price@ms-partner.ca',       '1-800-555-0208', 'https://support.microsoft.com');
INSERT INTO vendor VALUES (seq_vendor.NEXTVAL, 'Brother',   'Karen Mills',   'karen.mills@brother-partner.ca', '1-800-555-0209', 'https://www.brother.ca/support');
INSERT INTO vendor VALUES (seq_vendor.NEXTVAL, 'Jabra',     'Lars Nielsen',  'lars.nielsen@jabra-partner.ca',  '1-800-555-0210', 'https://www.jabra.com/support');

-- ASSET_TYPE (6 rows) -> ids 1-6
INSERT INTO asset_type VALUES (seq_asset_type.NEXTVAL, 'Laptop',     48);
INSERT INTO asset_type VALUES (seq_asset_type.NEXTVAL, 'Desktop',    60);
INSERT INTO asset_type VALUES (seq_asset_type.NEXTVAL, 'Monitor',    72);
INSERT INTO asset_type VALUES (seq_asset_type.NEXTVAL, 'Printer',    60);
INSERT INTO asset_type VALUES (seq_asset_type.NEXTVAL, 'Phone',      36);
INSERT INTO asset_type VALUES (seq_asset_type.NEXTVAL, 'Peripheral', 36);

-- CATEGORY (5 rows) -> ids 1-5, each routed to a default team
INSERT INTO category VALUES (seq_category.NEXTVAL, 2, 'Hardware',       'Broken or faulty devices such as laptops, monitors and printers');
INSERT INTO category VALUES (seq_category.NEXTVAL, 1, 'Software',       'Problems installing or using applications');
INSERT INTO category VALUES (seq_category.NEXTVAL, 3, 'Network',        'Wi-Fi, VPN, cabling and phone line problems');
INSERT INTO category VALUES (seq_category.NEXTVAL, 4, 'Access Request', 'New accounts, password resets and permission changes');
INSERT INTO category VALUES (seq_category.NEXTVAL, 1, 'Email',          'Mailbox, calendar and shared mailbox problems');

-- PRIORITY (5 rows) -> ids 1-5 (response hours, resolution hours)
INSERT INTO priority VALUES (seq_priority.NEXTVAL, 'Critical', 1,  4);
INSERT INTO priority VALUES (seq_priority.NEXTVAL, 'High',     2,  8);
INSERT INTO priority VALUES (seq_priority.NEXTVAL, 'Medium',   4,  24);
INSERT INTO priority VALUES (seq_priority.NEXTVAL, 'Low',      8,  72);
INSERT INTO priority VALUES (seq_priority.NEXTVAL, 'Planned',  24, 168);

-- TICKET_STATUS (5 rows) -> 1 Open, 2 In Progress, 3 Resolved, 4 Closed, 5 Cancelled
INSERT INTO ticket_status VALUES (seq_status.NEXTVAL, 'Open',        'N', 1);
INSERT INTO ticket_status VALUES (seq_status.NEXTVAL, 'In Progress', 'N', 2);
INSERT INTO ticket_status VALUES (seq_status.NEXTVAL, 'Resolved',    'N', 3);
INSERT INTO ticket_status VALUES (seq_status.NEXTVAL, 'Closed',      'Y', 4);
INSERT INTO ticket_status VALUES (seq_status.NEXTVAL, 'Cancelled',   'Y', 5);

COMMIT;

-- ---------- People ----------

-- EMPLOYEE (20 rows) -> ids 1001-1020. 1011-1020 are IT staff (technicians).
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 10,  'Aisha',   'Khan',     'aisha.khan@starscorp.ca',     '705-555-1001', 'Financial Analyst',           DATE '2021-03-15', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 20,  'Daniel',  'Moreau',   'daniel.moreau@starscorp.ca',  '705-555-1002', 'HR Advisor',                  DATE '2019-08-01', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 30,  'Priya',   'Nair',     'priya.nair@starscorp.ca',     '705-555-1003', 'Account Executive',           DATE '2022-01-10', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 40,  'Lucas',   'Silva',    'lucas.silva@starscorp.ca',    '705-555-1004', 'Content Specialist',          DATE '2023-05-22', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 50,  'Grace',   'Okafor',   'grace.okafor@starscorp.ca',   '705-555-1005', 'Operations Coordinator',      DATE '2020-11-02', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 60,  'Ethan',   'Clarke',   'ethan.clarke@starscorp.ca',   '705-555-1006', 'Legal Counsel',               DATE '2018-04-16', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 70,  'Mei',     'Lin',      'mei.lin@starscorp.ca',        '705-555-1007', 'Customer Support Agent',      DATE '2024-02-05', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 90,  'Omar',    'Haddad',   'omar.haddad@starscorp.ca',    '705-555-1008', 'Buyer',                       DATE '2021-09-13', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 100, 'Sofia',   'Rossi',    'sofia.rossi@starscorp.ca',    '705-555-1009', 'Research Scientist',          DATE '2022-07-18', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 10,  'Jacob',   'Thompson', 'jacob.thompson@starscorp.ca', '705-555-1010', 'Payroll Officer',             DATE '2017-06-05', 'N');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 80,  'Tendai',  'Moyo',     'tendai.moyo@starscorp.ca',    '705-555-1011', 'Service Desk Manager',        DATE '2016-02-01', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 80,  'Hannah',  'Wright',   'hannah.wright@starscorp.ca',  '705-555-1012', 'IT Support Technician',       DATE '2025-01-13', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 80,  'Ravi',    'Patel',    'ravi.patel@starscorp.ca',     '705-555-1013', 'IT Support Analyst',          DATE '2021-04-19', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 80,  'Chloe',   'Martin',   'chloe.martin@starscorp.ca',   '705-555-1014', 'Senior Desktop Engineer',     DATE '2018-10-08', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 80,  'Samuel',  'Adeyemi',  'samuel.adeyemi@starscorp.ca', '705-555-1015', 'Desktop Support Analyst',     DATE '2022-03-28', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 80,  'Nadia',   'Hussain',  'nadia.hussain@starscorp.ca',  '705-555-1016', 'Senior Network Engineer',     DATE '2017-09-11', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 80,  'Kevin',   'Tran',     'kevin.tran@starscorp.ca',     '705-555-1017', 'Network Technician',          DATE '2024-06-03', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 80,  'Laura',   'Bennett',  'laura.bennett@starscorp.ca',  '705-555-1018', 'Identity and Access Analyst', DATE '2020-05-25', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 80,  'Marcus',  'Reid',     'marcus.reid@starscorp.ca',    '705-555-1019', 'Senior Systems Engineer',     DATE '2016-11-14', 'Y');
INSERT INTO employee VALUES (seq_emp.NEXTVAL, 80,  'Julia',   'Novak',    'julia.novak@starscorp.ca',    '705-555-1020', 'Desktop Support Technician',  DATE '2025-03-10', 'Y');

-- TECHNICIAN (10 rows) -> ids 501-510 (team, level, workload limit, available?)
INSERT INTO technician VALUES (seq_tech.NEXTVAL, 1011, 1, 'Manager',      20, 'Y');
INSERT INTO technician VALUES (seq_tech.NEXTVAL, 1012, 1, 'Junior',       10, 'Y');
INSERT INTO technician VALUES (seq_tech.NEXTVAL, 1013, 1, 'Intermediate', 15, 'Y');
INSERT INTO technician VALUES (seq_tech.NEXTVAL, 1014, 2, 'Senior',       15, 'Y');
INSERT INTO technician VALUES (seq_tech.NEXTVAL, 1015, 2, 'Intermediate', 15, 'Y');
INSERT INTO technician VALUES (seq_tech.NEXTVAL, 1016, 3, 'Senior',       15, 'Y');
INSERT INTO technician VALUES (seq_tech.NEXTVAL, 1017, 3, 'Junior',       10, 'Y');
INSERT INTO technician VALUES (seq_tech.NEXTVAL, 1018, 4, 'Intermediate', 15, 'Y');
INSERT INTO technician VALUES (seq_tech.NEXTVAL, 1019, 5, 'Senior',       12, 'Y');
INSERT INTO technician VALUES (seq_tech.NEXTVAL, 1020, 2, 'Junior',       10, 'N');  -- on leave

COMMIT;

-- ---------- Assets ----------

-- ASSET (12 rows) -> ids 3001-3012
INSERT INTO asset VALUES (seq_asset.NEXTVAL, 1, 201, 'STR-LT-0001', 'DL7450-8H2K1',  'Latitude 7450',            DATE '2024-03-15', 1849.99, DATE '2027-03-15', 'Assigned');
INSERT INTO asset VALUES (seq_asset.NEXTVAL, 1, 202, 'STR-LT-0002', 'LNT14-5PQ88',   'ThinkPad T14 Gen 5',       DATE '2023-09-01', 1599.00, DATE '2026-09-01', 'Assigned');
INSERT INTO asset VALUES (seq_asset.NEXTVAL, 1, 204, 'STR-LT-0003', 'APMBA-M3X21',   'MacBook Air 13 M3',        DATE '2024-06-10', 1499.00, DATE '2025-06-10', 'Assigned');
INSERT INTO asset VALUES (seq_asset.NEXTVAL, 2, 203, 'STR-DT-0001', 'HPED-800G9-77', 'EliteDesk 800 G9',         DATE '2023-01-20', 1199.00, DATE '2026-01-20', 'Assigned');
INSERT INTO asset VALUES (seq_asset.NEXTVAL, 3, 201, 'STR-MN-0001', 'DLP27-4KQE-05', 'P2723QE 27-inch',          DATE '2024-03-15',  529.99, DATE '2027-03-15', 'Assigned');
INSERT INTO asset VALUES (seq_asset.NEXTVAL, 3, 207, 'STR-MN-0002', 'SMS8-32-9912',  'ViewFinity S8 32-inch',    DATE '2023-11-05',  649.00, DATE '2026-11-05', 'Assigned');
INSERT INTO asset VALUES (seq_asset.NEXTVAL, 4, 203, 'STR-PR-0001', 'HPLJ4001-3381', 'LaserJet Pro 4001dn',      DATE '2022-08-12',  459.00, DATE '2025-08-12', 'Assigned');
INSERT INTO asset VALUES (seq_asset.NEXTVAL, 4, 209, 'STR-PR-0002', 'BRHL5210-0457', 'HL-L5210DW',               DATE '2024-10-01',  389.00, DATE '2026-10-01', 'In Repair');
INSERT INTO asset VALUES (seq_asset.NEXTVAL, 5, 205, 'STR-PH-0001', 'CS8845-22F1',   'IP Phone 8845',            DATE '2022-02-14',  499.00, DATE '2025-02-14', 'Assigned');
INSERT INTO asset VALUES (seq_asset.NEXTVAL, 6, 206, 'STR-PE-0001', 'LGMXK-0087',    'MX Keys Keyboard',         DATE '2025-01-08',  139.99, DATE '2026-01-08', 'In Stock');
INSERT INTO asset VALUES (seq_asset.NEXTVAL, 6, 210, 'STR-PE-0002', 'JBEV65-5520',   'Evolve2 65 Headset',       DATE '2024-02-05',  289.00, DATE '2026-02-05', 'Assigned');
INSERT INTO asset VALUES (seq_asset.NEXTVAL, 1, 202, 'STR-LT-0004', 'LNX1C-9T001',   'ThinkPad X1 Carbon Gen 7', DATE '2019-05-20', 2199.00, DATE '2022-05-20', 'Retired');

-- ASSET_ASSIGNMENT (13 rows). Blank returned_date = employee still has it.
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3002, 1010, DATE '2023-09-05', DATE '2025-06-30', 'New laptop. Returned when employee left');
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3012, 1010, DATE '2019-05-27', DATE '2023-09-05', 'Replaced by newer model');
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3001, 1001, DATE '2024-03-20', NULL,              'New, sealed box');
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3002, 1003, DATE '2025-07-07', NULL,              'Re-imaged, small scratch on lid');
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3003, 1004, DATE '2024-06-12', NULL,              'New');
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3004, 1005, DATE '2023-01-25', NULL,              'New');
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3005, 1001, DATE '2024-03-20', NULL,              'New');
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3006, 1009, DATE '2023-11-10', NULL,              'New');
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3007, 1005, DATE '2022-08-15', NULL,              'Shared printer, Operations floor');
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3009, 1007, DATE '2024-02-06', NULL,              'Used, good condition');
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3011, 1007, DATE '2024-02-06', NULL,              'New');
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3010, 1002, DATE '2025-01-10', DATE '2025-10-15', 'Returned, works fine');
INSERT INTO asset_assignment VALUES (seq_asset_assign.NEXTVAL, 3008, 1006, DATE '2024-10-03', TRUNC(SYSDATE) - 9, 'Returned for vendor repair');

COMMIT;

-- ---------- Tickets ----------
SAVEPOINT before_tickets;

-- TICKET (15 rows) -> ids 5001-5015
-- category: 1 Hardware 2 Software 3 Network 4 Access Request 5 Email
-- priority: 1 Critical 2 High 3 Medium 4 Low 5 Planned
-- status:   1 Open 2 In Progress 3 Resolved 4 Closed 5 Cancelled
INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1001, 3001, 1, 2, 4, 'Laptop will not turn on',
        'Laptop does not power on even when plugged in. The charging light flashes orange.', NULL, 'Portal',
        SYSTIMESTAMP - NUMTODSINTERVAL(600, 'HOUR'), SYSTIMESTAMP - NUMTODSINTERVAL(576, 'HOUR'));

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1003, 3002, 2, 3, 4, 'Excel crashes with large files',
        'Excel closes without warning when opening the monthly sales report (40 MB).', NULL, 'Email',
        SYSTIMESTAMP - NUMTODSINTERVAL(560, 'HOUR'), SYSTIMESTAMP - NUMTODSINTERVAL(520, 'HOUR'));

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1007, 3009, 3, 2, 4, 'Desk phone has no dial tone',
        'Desk phone shows "Registering" and there is no dial tone.', NULL, 'Walk-in',
        SYSTIMESTAMP - NUMTODSINTERVAL(520, 'HOUR'), SYSTIMESTAMP - NUMTODSINTERVAL(500, 'HOUR'));

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1010, NULL, 4, 2, 4, 'Password reset for payroll system',
        'Locked out of the payroll system after the password expired. Payroll runs today.', NULL, 'Phone',
        SYSTIMESTAMP - NUMTODSINTERVAL(480, 'HOUR'), SYSTIMESTAMP - NUMTODSINTERVAL(470, 'HOUR'));

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1005, 3007, 1, 3, 4, 'Printer jams on every job',
        'The Operations printer jams on almost every print job.', NULL, 'Portal',
        SYSTIMESTAMP - NUMTODSINTERVAL(450, 'HOUR'), SYSTIMESTAMP - NUMTODSINTERVAL(420, 'HOUR'));

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1009, 3006, 1, 4, 4, 'Monitor flickers',
        'Monitor flickers every few minutes and sometimes goes black.', NULL, 'Portal',
        SYSTIMESTAMP - NUMTODSINTERVAL(400, 'HOUR'), SYSTIMESTAMP - NUMTODSINTERVAL(300, 'HOUR'));

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1004, 3003, 2, 3, 3, 'Cannot install design software',
        'The installer asks for an admin password when installing the design app.', NULL, 'Portal',
        SYSTIMESTAMP - NUMTODSINTERVAL(300, 'HOUR'), NULL);

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1006, 3008, 1, 2, 3, 'Printer shows error 50.4',
        'The Legal printer shows error 50.4 and will not print contracts.', NULL, 'Phone',
        SYSTIMESTAMP - NUMTODSINTERVAL(260, 'HOUR'), NULL);

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1001, 3005, 1, 3, 4, 'Second monitor not detected',
        'Laptop does not detect the second monitor after docking.', NULL, 'Portal',
        SYSTIMESTAMP - NUMTODSINTERVAL(200, 'HOUR'), SYSTIMESTAMP - NUMTODSINTERVAL(180, 'HOUR'));

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1008, NULL, 5, 4, 4, 'Shared mailbox missing',
        'The Procurement shared mailbox no longer shows in Outlook.', NULL, 'Email',
        SYSTIMESTAMP - NUMTODSINTERVAL(150, 'HOUR'), SYSTIMESTAMP - NUMTODSINTERVAL(140, 'HOUR'));

-- 5011 is a reopen of 5001 (business rule 13)
INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1001, 3001, 1, 1, 2, 'Laptop battery swelling again',
        'The new battery is swelling and the laptop case is lifting. Same laptop as ticket 5001.', 5001, 'Phone',
        SYSTIMESTAMP - NUMTODSINTERVAL(2, 'HOUR'), NULL);

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1003, NULL, 3, 2, 2, 'VPN drops every few minutes',
        'VPN disconnects every 5 to 10 minutes when working from home.', NULL, 'Portal',
        SYSTIMESTAMP - NUMTODSINTERVAL(7, 'HOUR'), NULL);

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1007, 3011, 1, 3, 1, 'Headset microphone not working',
        'Customers cannot hear me on calls. The headset microphone seems dead.', NULL, 'Portal',
        SYSTIMESTAMP - NUMTODSINTERVAL(30, 'HOUR'), NULL);

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1009, NULL, 4, 5, 1, 'Access to research shared drive',
        'Please give me read and write access to the Research shared drive for the new project.', NULL, 'Portal',
        SYSTIMESTAMP - NUMTODSINTERVAL(10, 'HOUR'), NULL);

INSERT INTO ticket (ticket_id, requester_emp_id, asset_id, category_id, priority_id, status_id, title, description, original_ticket_id, channel, created_at, closed_at)
VALUES (seq_ticket.NEXTVAL, 1004, NULL, 2, 4, 5, 'Request new font licence',
        'Need a licence for a new font family for the brand refresh.', NULL, 'Email',
        SYSTIMESTAMP - NUMTODSINTERVAL(100, 'HOUR'), SYSTIMESTAMP - NUMTODSINTERVAL(98, 'HOUR'));

-- Business rule 4: SLA deadline = created_at + resolution hours (correlated subquery UPDATE)
UPDATE ticket t
SET    t.due_at = t.created_at + NUMTODSINTERVAL(
         (SELECT p.resolution_hours FROM priority p WHERE p.priority_id = t.priority_id), 'HOUR');

-- TICKET_ASSIGNMENT (15 rows). Blank unassigned_at = current technician.
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5001, 504, SYSTIMESTAMP - NUMTODSINTERVAL(599, 'HOUR'),   NULL, 'Hardware fault, sent to Desktop Support');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5002, 502, SYSTIMESTAMP - NUMTODSINTERVAL(559, 'HOUR'),   SYSTIMESTAMP - NUMTODSINTERVAL(556, 'HOUR'), 'First line check');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5002, 503, SYSTIMESTAMP - NUMTODSINTERVAL(556, 'HOUR'),   NULL, 'Needs Office repair, escalated');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5003, 506, SYSTIMESTAMP - NUMTODSINTERVAL(519, 'HOUR'),   NULL, 'Phone line problem');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5004, 508, SYSTIMESTAMP - NUMTODSINTERVAL(479.8, 'HOUR'), NULL, 'Urgent: payroll runs today');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5005, 505, SYSTIMESTAMP - NUMTODSINTERVAL(449, 'HOUR'),   NULL, 'Printer hardware');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5006, 510, SYSTIMESTAMP - NUMTODSINTERVAL(399, 'HOUR'),   NULL, 'Monitor check');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5007, 503, SYSTIMESTAMP - NUMTODSINTERVAL(299, 'HOUR'),   NULL, 'Software install');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5008, 504, SYSTIMESTAMP - NUMTODSINTERVAL(259, 'HOUR'),   NULL, 'Printer error, may need vendor');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5009, 505, SYSTIMESTAMP - NUMTODSINTERVAL(199, 'HOUR'),   NULL, 'Docking problem');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5010, 502, SYSTIMESTAMP - NUMTODSINTERVAL(149, 'HOUR'),   NULL, 'Mailbox permissions');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5011, 504, SYSTIMESTAMP - NUMTODSINTERVAL(1.9, 'HOUR'),   NULL, 'Same technician as original ticket 5001');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5012, 507, SYSTIMESTAMP - NUMTODSINTERVAL(6.9, 'HOUR'),   SYSTIMESTAMP - NUMTODSINTERVAL(6, 'HOUR'), 'First network check');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5012, 506, SYSTIMESTAMP - NUMTODSINTERVAL(6, 'HOUR'),     NULL, 'Needs senior network skills');
INSERT INTO ticket_assignment VALUES (seq_ticket_assign.NEXTVAL, 5013, 502, SYSTIMESTAMP - NUMTODSINTERVAL(29, 'HOUR'),    NULL, 'Headset check');

-- TICKET_UPDATE (15 rows): status/priority changes and work notes
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5001, 504, 'Status',   'Open',        'In Progress', 'Started work on the laptop.',                          'N', SYSTIMESTAMP - NUMTODSINTERVAL(598, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5001, 504, 'Note',     NULL,          NULL,          'Battery is swollen. Replaced it with a new battery.',  'N', SYSTIMESTAMP - NUMTODSINTERVAL(596, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5001, 504, 'Status',   'In Progress', 'Resolved',    'Laptop powers on with the new battery.',               'N', SYSTIMESTAMP - NUMTODSINTERVAL(595, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5001, 501, 'Status',   'Resolved',    'Closed',      'User confirmed the fix.',                              'N', SYSTIMESTAMP - NUMTODSINTERVAL(576, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5002, 501, 'Priority', 'Low',         'Medium',      'User cannot finish month-end reports.',                'N', SYSTIMESTAMP - NUMTODSINTERVAL(558, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5002, 503, 'Note',     NULL,          NULL,          'Office build is two years old. Plan to update.',       'Y', SYSTIMESTAMP - NUMTODSINTERVAL(550, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5006, 510, 'Note',     NULL,          NULL,          'Waiting for a replacement display cable.',             'N', SYSTIMESTAMP - NUMTODSINTERVAL(380, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5008, 504, 'Note',     NULL,          NULL,          'Opened repair case with Brother. Loan printer given.', 'Y', SYSTIMESTAMP - NUMTODSINTERVAL(250, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5011, 501, 'Priority', 'High',        'Critical',    'A swollen battery is a safety risk.',                  'N', SYSTIMESTAMP - NUMTODSINTERVAL(1.95, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5011, 504, 'Status',   'Open',        'In Progress', 'Laptop powered off and collected from the user.',      'N', SYSTIMESTAMP - NUMTODSINTERVAL(1.5, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5012, 507, 'Status',   'Open',        'In Progress', 'Checking VPN logs.',                                   'N', SYSTIMESTAMP - NUMTODSINTERVAL(6.5, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5012, 501, 'Note',     NULL,          NULL,          'Reassigned to Nadia Hussain (senior network).',        'Y', SYSTIMESTAMP - NUMTODSINTERVAL(6, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5013, 502, 'Note',     NULL,          NULL,          'Asked the user to try another USB port.',              'N', SYSTIMESTAMP - NUMTODSINTERVAL(20, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5015, 501, 'Status',   'Open',        'Cancelled',   'User no longer needs the licence.',                    'N', SYSTIMESTAMP - NUMTODSINTERVAL(98, 'HOUR'));
INSERT INTO ticket_update VALUES (seq_ticket_update.NEXTVAL, 5010, 502, 'Status',   'In Progress', 'Resolved',    'Mailbox permission added again.',                      'N', SYSTIMESTAMP - NUMTODSINTERVAL(144, 'HOUR'));

-- RESOLUTION (10 rows): one per solved ticket (5001-5010)
INSERT INTO resolution VALUES (seq_resolution.NEXTVAL, 5001, 504, 'Replaced',   'Swollen battery',                'Replaced the laptop battery under warranty.',                 SYSTIMESTAMP - NUMTODSINTERVAL(595, 'HOUR'));
INSERT INTO resolution VALUES (seq_resolution.NEXTVAL, 5002, 503, 'Fixed',      'Outdated Office build',          'Updated Office to the latest build and repaired the install.', SYSTIMESTAMP - NUMTODSINTERVAL(530, 'HOUR'));
INSERT INTO resolution VALUES (seq_resolution.NEXTVAL, 5003, 506, 'Fixed',      'Faulty network cable',           'Replaced the patch cable between the phone and wall port.',   SYSTIMESTAMP - NUMTODSINTERVAL(514, 'HOUR'));
INSERT INTO resolution VALUES (seq_resolution.NEXTVAL, 5004, 508, 'Fixed',      'Password expired',               'Reset the password and turned on self-service reset.',        SYSTIMESTAMP - NUMTODSINTERVAL(479, 'HOUR'));
INSERT INTO resolution VALUES (seq_resolution.NEXTVAL, 5005, 505, 'Fixed',      'Worn pickup roller',             'Replaced the pickup roller and cleaned the paper path.',      SYSTIMESTAMP - NUMTODSINTERVAL(430, 'HOUR'));
INSERT INTO resolution VALUES (seq_resolution.NEXTVAL, 5006, 510, 'Replaced',   'Faulty display cable',           'Replaced the DisplayPort cable.',                             SYSTIMESTAMP - NUMTODSINTERVAL(320, 'HOUR'));
INSERT INTO resolution VALUES (seq_resolution.NEXTVAL, 5007, 503, 'Workaround', 'Missing admin rights',           'Installed the app through the company software portal.',     SYSTIMESTAMP - NUMTODSINTERVAL(290, 'HOUR'));
INSERT INTO resolution VALUES (seq_resolution.NEXTVAL, 5008, 504, 'Workaround', 'Fuser unit failure',             'Sent the printer to the vendor for repair. Gave a loan printer.', SYSTIMESTAMP - NUMTODSINTERVAL(248, 'HOUR'));
INSERT INTO resolution VALUES (seq_resolution.NEXTVAL, 5009, 505, 'Fixed',      'Faulty display cable',           'Replaced the USB-C display cable on the dock.',               SYSTIMESTAMP - NUMTODSINTERVAL(197, 'HOUR'));
INSERT INTO resolution VALUES (seq_resolution.NEXTVAL, 5010, 502, 'Fixed',      'Mailbox permission not applied', 'Added the user back to the shared mailbox group.',            SYSTIMESTAMP - NUMTODSINTERVAL(144, 'HOUR'));

COMMIT;

-- ---------- MERGE: update vendor contacts from a new supplier list ----------
-- Dell and Lenovo exist -> UPDATE. Acer is new -> INSERT.
MERGE INTO vendor v
USING (SELECT 'Dell'   AS vendor_name, 'Sarah Quinn' AS contact_name, 'sarah.quinn@dell-partner.ca' AS contact_email, '1-800-555-0301' AS contact_phone FROM dual
       UNION ALL
       SELECT 'Lenovo', 'Tom Becker',  'tom.becker@lenovo-partner.ca', '1-800-555-0302' FROM dual
       UNION ALL
       SELECT 'Acer',   'Tina Brooks', 'tina.brooks@acer-partner.ca',  '1-800-555-0303' FROM dual) src
ON (v.vendor_name = src.vendor_name)
WHEN MATCHED THEN
  UPDATE SET v.contact_name  = src.contact_name,
             v.contact_email = src.contact_email,
             v.contact_phone = src.contact_phone
WHEN NOT MATCHED THEN
  INSERT (vendor_id, vendor_name, contact_name, contact_email, contact_phone)
  VALUES (seq_vendor.NEXTVAL, src.vendor_name, src.contact_name, src.contact_email, src.contact_phone);

COMMIT;

-- ---------- TCL demo: SAVEPOINT and ROLLBACK TO ----------
SAVEPOINT before_test;
INSERT INTO department VALUES (seq_dept.NEXTVAL, 'Test Department', 'CC-TEST', NULL);
SELECT COUNT(*) AS dept_count_after_insert FROM department;     -- 11
ROLLBACK TO before_test;
SELECT COUNT(*) AS dept_count_after_rollback FROM department;   -- 10
COMMIT;

-- ---------- Row counts (screenshot this) ----------
SELECT 'DEPARTMENT' AS table_name, COUNT(*) AS row_count FROM department UNION ALL
SELECT 'SUPPORT_TEAM',      COUNT(*) FROM support_team      UNION ALL
SELECT 'VENDOR',            COUNT(*) FROM vendor            UNION ALL
SELECT 'ASSET_TYPE',        COUNT(*) FROM asset_type        UNION ALL
SELECT 'CATEGORY',          COUNT(*) FROM category          UNION ALL
SELECT 'PRIORITY',          COUNT(*) FROM priority          UNION ALL
SELECT 'TICKET_STATUS',     COUNT(*) FROM ticket_status     UNION ALL
SELECT 'EMPLOYEE',          COUNT(*) FROM employee          UNION ALL
SELECT 'TECHNICIAN',        COUNT(*) FROM technician        UNION ALL
SELECT 'ASSET',             COUNT(*) FROM asset             UNION ALL
SELECT 'ASSET_ASSIGNMENT',  COUNT(*) FROM asset_assignment  UNION ALL
SELECT 'TICKET',            COUNT(*) FROM ticket            UNION ALL
SELECT 'TICKET_ASSIGNMENT', COUNT(*) FROM ticket_assignment UNION ALL
SELECT 'TICKET_UPDATE',     COUNT(*) FROM ticket_update     UNION ALL
SELECT 'RESOLUTION',        COUNT(*) FROM resolution        UNION ALL
SELECT 'AUDIT_LOG',         COUNT(*) FROM audit_log;
