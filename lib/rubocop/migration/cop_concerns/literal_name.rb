# frozen_string_literal: true

module RuboCop
  module Migration
    module CopConcerns
      module LiteralName
        private

        # Table and column names are only known statically when written as a symbol or string literal.
        # @param node [RuboCop::AST::Node, nil]
        # @return [String, nil] `nil` when the name is given by anything else, such as a variable.
        def literal_name_from(node)
          node.value.to_s if node&.type?(:str, :sym)
        end
      end
    end
  end
end
