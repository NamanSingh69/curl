p='rails/activerecord/lib/active_record/associations/has_many_association.rb'; s=open(p).read()
a='''          count = delete_count(method, scope)
          update_counter(-count)
'''
assert a in s
s=s.replace(a,'''          count = delete_count(method, scope)
          nullify_in_memory(target) unless method == :delete_all
          update_counter(-count)
''')
a='''            update_counter(-delete_count(method, scope))
'''
assert a in s
s=s.replace(a,a+'''            nullify_in_memory(records) unless method == :delete_all
''')
a='''        def delete_or_nullify_all_records(method)'''
s=s.replace(a,'''        # The rows were updated without the records, which would otherwise see no change when
        # they are added again.
        def nullify_in_memory(records)
          attributes = nullified_owner_attributes
          foreign_key = Array(reflection.foreign_key).map(&:to_s)
          owner_key = Array(reflection.active_record_primary_key).map { |key| owner.read_attribute(key) }
          records.each do |record|
            next if record.new_record? || record.frozen?
            next unless foreign_key.map { |key| record.attribute_in_database(key) } == owner_key
            attributes.each do |name, value|
              next if record.will_save_change_to_attribute?(name.to_s)
              record._write_attribute(name.to_s, value)
              record.send(:clear_attribute_change, name.to_s)
            end
          end
        end

'''+a,1)
open(p,'w').write(s)
p='rails/activerecord/lib/active_record/transactions.rb'; s=open(p).read()
a='@id_attributes.key?(name) || @early_keys.include?(name)'
assert a in s
s=s.replace(a,a+' ||\n          @record.class.counter_cache_column?(name)')
open(p,'w').write(s)
