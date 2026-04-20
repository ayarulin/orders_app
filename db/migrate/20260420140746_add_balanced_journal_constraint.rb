class AddBalancedJournalConstraint < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      CREATE OR REPLACE FUNCTION check_journal_balanced()
      RETURNS trigger
      LANGUAGE plpgsql
      AS $$
      DECLARE
        target_journal_id bigint;
        total bigint;
      BEGIN
        target_journal_id := COALESCE(NEW.journal_id, OLD.journal_id);

        SELECT COALESCE(SUM(amount_cents), 0)
        INTO total
        FROM journal_entries
        WHERE journal_id = target_journal_id;

        IF total <> 0 THEN
          RAISE EXCEPTION
            'Journal % is not balanced: sum(amount_cents) = %',
            target_journal_id,
            total;
        END IF;

        RETURN NULL;
      END;
      $$;
    SQL

    execute <<~SQL
      CREATE CONSTRAINT TRIGGER journal_entries_must_balance
      AFTER INSERT OR UPDATE OR DELETE ON journal_entries
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW
      EXECUTE FUNCTION check_journal_balanced();
    SQL
  end

  def down
    execute <<~SQL
      DROP TRIGGER IF EXISTS journal_entries_must_balance ON journal_entries;
    SQL

    execute <<~SQL
      DROP FUNCTION IF EXISTS check_journal_balanced();
    SQL
  end
end
