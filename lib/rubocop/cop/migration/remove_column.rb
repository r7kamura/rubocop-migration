# frozen_string_literal: true

require 'active_support/inflector'
require 'pathname'

module RuboCop
  module Cop
    module Migration
      # Make sure the column is already ignored by the running app before removing it.
      #
      # Active Record caches database columns at runtime, so if you drop a column, it can cause exceptions until your app reboots.
      #
      # Note that since this cop goes to read arbitrary model files,
      # false negatives occur in situations where RuboCop's cache is being used.
      #
      # @safety
      #   The logic to check if it is included in `ignored_columns` may fail.
      #
      # @example
      #   # bad
      #   class User < ApplicationRecord
      #   end
      #
      #   class RemoveUsersSomeColumn < ActiveRecord::Migration[7.0]
      #     def change
      #       remove_column :users, :some_column
      #     end
      #   end
      #
      #   # good
      #   class User < ApplicationRecord
      #     self.ignored_columns += %w[some_column]
      #   end
      #
      #   class RemoveUsersSomeColumn < ActiveRecord::Migration[7.0]
      #     def change
      #       remove_column :users, :some_column
      #     end
      #   end
      class RemoveColumn < RuboCop::Cop::Base
        include ::RuboCop::Migration::CopConcerns::LiteralName

        MSG = 'Make sure the column is already ignored by the running app before removing it.'

        RESTRICT_ON_SEND = %i[
          remove_column
        ].freeze

        # @param node [RuboCop::AST::SendNode]
        # @return [void]
        def on_send(node)
          return unless bad?(node)

          add_offense(node)
        end
        alias on_csend on_send

        private

        # @!method ignored_columns?(node)
        #   @param node [RuboCop::AST::Node]
        #   @return [Boolean]
        def_node_matcher :ignored_columns?, <<~PATTERN
          (send
            self
            :ignored_columns
            ...
          )
        PATTERN

        # @!method remove_column?(node)
        #   @param node [RuboCop::AST::SendNode]
        #   @return [Boolean]
        def_node_matcher :remove_column?, <<~PATTERN
          (send
            nil?
            :remove_column
            ...
          )
        PATTERN

        # @!method ignored_column_nodes_from(node)
        #   @param node [RuboCop::AST::Node]
        #   @return [Array<String, Symbol>, nil]
        def_node_matcher :ignored_column_nodes_from, <<~PATTERN
          `{
            (op_asgn
              (send
                self
                :ignored_columns
                ...
              )
              :+
              (array
                ({str sym} $_)*
              )
            )

            (send
              self
              :ignored_columns=
              (array
                ({str sym} $_)*
              )
            )
          }
        PATTERN

        # @param node [RuboCop::AST::SendNode]
        # @return [Boolean]
        def bad?(node)
          remove_column?(node) &&
            !ignored?(node)
        end

        # @param node [RuboCop::AST::SendNode]
        # @return [String, nil]
        def find_column_name_from(node)
          literal_name_from(node.arguments[1])
        end

        # @param table_name [String]
        # @return [Array<String>]
        def find_ignored_column_names_from(table_name)
          pathname = model_pathname_from(
            directory: ::Pathname.new('app/models'),
            snake_cased_model_name: singularize(table_name)
          )
          return [] unless pathname

          ignored_column_nodes = ignored_column_nodes_from(
            parse(
              content: pathname.read,
              path: pathname.to_s
            )
          )
          return [] unless ignored_column_nodes

          ignored_column_nodes.map(&:to_s)
        end

        # @param node [RuboCop::AST::SendNode]
        # @return [String, nil]
        def find_table_name_from(node)
          literal_name_from(node.first_argument)
        end

        # @note This method returns `true` if the table name or the column name cannot be determined.
        # @param node [RuboCop::AST::SendNode]
        # @return [Boolean]
        def ignored?(node)
          table_name = find_table_name_from(node)
          column_name = find_column_name_from(node)
          return true unless table_name && column_name

          find_ignored_column_names_from(table_name).include?(column_name)
        end

        # @note Tries `accounts_user.rb` first, then namespaces such as `accounts/user.rb`.
        # @param directory [Pathname]
        # @param snake_cased_model_name [String]
        # @return [Pathname, nil]
        def model_pathname_from(
          directory:,
          snake_cased_model_name:
        )
          pathname = directory.join("#{snake_cased_model_name}.rb")
          return pathname if pathname.exist?

          snake_cased_model_name.scan(/(?<=[^_])_(?=[^_])/) do
            namespace = ::Regexp.last_match.pre_match
            next unless directory.join(namespace).directory?

            pathname = model_pathname_from(
              directory: directory.join(namespace),
              snake_cased_model_name: ::Regexp.last_match.post_match
            )
            return pathname if pathname
          end
          nil
        end

        # @param content [String]
        # @param path [String]
        # @return [RuboCop::AST::Node]
        def parse(
          content:,
          path:
        )
          Parser.call(
            content: content,
            parser_engine: respond_to?(:parser_engine) ? parser_engine : :parser_whitequark,
            path: path,
            target_ruby_version: target_ruby_version
          )
        end

        # @param plural [String]
        # @return [String]
        def singularize(plural)
          ::ActiveSupport::Inflector.singularize(plural)
        end

        class Parser
          class << self
            # @param content [String]
            # @param parser_engine [Symbol]
            # @param path [String]
            # @param target_ruby_version [#to_s]
            # @return [RuboCop::AST::Node]
            def call(
              content:,
              parser_engine:,
              path:,
              target_ruby_version:
            )
              new(
                content: content,
                parser_engine: parser_engine,
                path: path,
                target_ruby_version: target_ruby_version
              ).call
            end
          end

          # @param content [String]
          # @param parser_engine [Symbol]
          # @param path [String]
          # @param target_ruby_version [#to_s]
          def initialize(
            content:,
            parser_engine:,
            path:,
            target_ruby_version:
          )
            @content = content
            @parser_engine = parser_engine
            @path = path
            @target_ruby_version = target_ruby_version
          end

          # @return [RuboCop::AST::Node]
          def call
            ::RuboCop::ProcessedSource.new(
              @content,
              @target_ruby_version,
              @path,
              parser_engine: @parser_engine
            ).ast
          end
        end
      end
    end
  end
end
