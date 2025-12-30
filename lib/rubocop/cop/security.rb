# frozen_string_literal: true

module RuboCop
  module Cop
    module Security # rubocop:disable Style/Documentation
      autoload :CompoundHash, "#{__dir__}/security/compound_hash"
      autoload :Eval, "#{__dir__}/security/eval"
      autoload :IoMethods, "#{__dir__}/security/io_methods"
      autoload :JSONLoad, "#{__dir__}/security/json_load"
      autoload :MarshalLoad, "#{__dir__}/security/marshal_load"
      autoload :Open, "#{__dir__}/security/open"
      autoload :YAMLLoad, "#{__dir__}/security/yaml_load"
    end
  end
end
