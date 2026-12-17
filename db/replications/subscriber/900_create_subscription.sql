-- запускається на subscriber після застосування міграцій (DDL логічна реплікація не переносить)
CREATE SUBSCRIPTION tp_sub
CONNECTION 'host=db port=5432 dbname=traveler user=repuser password=rep_pass'
PUBLICATION tp_pub
WITH (create_slot = true, slot_name = 'tp_sub_slot', copy_data = true, enabled = true);
