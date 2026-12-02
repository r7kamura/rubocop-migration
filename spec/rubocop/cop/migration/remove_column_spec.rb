# frozen_string_literal: true

require 'pathname'

RSpec.describe RuboCop::Cop::Migration::RemoveColumn, :config do
  before do
    model_pathname.parent.mkpath
    model_pathname.write(model_content)
  end

  after do
    model_pathname.delete
  end

  let(:model_path) do
    'app/models/user.rb'
  end

  let(:model_pathname) do
    Pathname.new(model_path)
  end

  let(:model_content) do
    <<~RUBY
      class User < ApplicationRecord
        self.ignored_columns += %w[some_column]
      end
    RUBY
  end

  context 'when the column is ignored by `self.ignored_columns += %w[...]`' do
    it 'does not register an offense' do
      expect_no_offenses(<<~RUBY)
        class RemoveUsersSomeColumn < ActiveRecord::Migration[7.0]
          def change
            remove_column :users, :some_column
          end
        end
      RUBY
    end
  end

  context 'with parser_prism engine' do
    around do |example|
      origin = ENV.fetch('PARSER_ENGINE', nil)
      ENV['PARSER_ENGINE'] = 'parser_prism'
      example.run
      ENV['PARSER_ENGINE'] = origin
    end

    it 'does not register an offense' do
      expect_no_offenses(<<~RUBY)
        class RemoveUsersSomeColumn < ActiveRecord::Migration[7.0]
          def change
            remove_column :users, :some_column
          end
        end
      RUBY
    end
  end

  context 'when the column is not ignored by `self.ignored_columns = %w[...]`' do
    let(:model_content) do
      <<~RUBY
        class User < ApplicationRecord
          self.ignored_columns = %w[some_column]
        end
      RUBY
    end

    it 'does not register an offense' do
      expect_no_offenses(<<~RUBY)
        class RemoveUsersSomeColumn < ActiveRecord::Migration[7.0]
          def change
            remove_column :users, :some_column
          end
        end
      RUBY
    end
  end

  context 'when the column is not ignored by `self.ignored_columns += %i[...]`' do
    let(:model_content) do
      <<~RUBY
        class User < ApplicationRecord
          self.ignored_columns = %i[some_column]
        end
      RUBY
    end

    it 'does not register an offense' do
      expect_no_offenses(<<~RUBY)
        class RemoveUsersSomeColumn < ActiveRecord::Migration[7.0]
          def change
            remove_column :users, :some_column
          end
        end
      RUBY
    end
  end

  context 'when the column is not included in `ignored_columns`' do
    let(:model_path) do
      'app/models/some_model.rb'
    end

    it 'registers an offense' do
      expect_offense(<<~RUBY)
        class RemoveUsersSomeColumn < ActiveRecord::Migration[7.0]
          def change
            remove_column :users, :some_column
            ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Make sure the column is already ignored by the running app before removing it.
          end
        end
      RUBY
    end
  end

  context 'when the column is ignored by a namespaced model' do
    let(:model_path) do
      'app/models/accounts/user.rb'
    end

    let(:model_content) do
      <<~RUBY
        module Accounts
          class User < ApplicationRecord
            self.ignored_columns += %w[some_column]
          end
        end
      RUBY
    end

    it 'does not register an offense' do
      expect_no_offenses(<<~RUBY)
        class RemoveAccountsUsersSomeColumn < ActiveRecord::Migration[7.0]
          def change
            remove_column :accounts_users, :some_column
          end
        end
      RUBY
    end

    it 'registers an offense for a column it does not ignore' do
      expect_offense(<<~RUBY)
        class RemoveAccountsUsersOtherColumn < ActiveRecord::Migration[7.0]
          def change
            remove_column :accounts_users, :other_column
            ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Make sure the column is already ignored by the running app before removing it.
          end
        end
      RUBY
    end
  end

  context 'when table name is non literal node' do
    it 'does not register an offense' do
      expect_no_offenses(<<~RUBY)
        class RemoveSomeColumn < ActiveRecord::Migration[7.0]
          def change
            remove_column table_name, :some_column
          end
        end
      RUBY
    end
  end

  context 'when the table name is not a literal' do
    it 'does not register an offense' do
      expect_no_offenses(<<~RUBY)
        class RemoveSomeColumn < ActiveRecord::Migration[7.0]
          def change
            %i[users posts].each do |table|
              remove_column table, :some_column
            end
          end
        end
      RUBY
    end
  end

  context 'when the column name is not a literal' do
    it 'does not register an offense' do
      expect_no_offenses(<<~RUBY)
        class RemoveUsersColumns < ActiveRecord::Migration[7.0]
          def change
            %i[some_column other_column].each do |column|
              remove_column :users, column
            end
          end
        end
      RUBY
    end
  end
end
