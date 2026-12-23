defmodule Rookery.ProvidesTest do
  use ExUnit.Case, async: true

  describe "provider/1" do
    test "returns the module a present app provides under a name" do
      assert Rookery.provider(:greeter) == Rookery.Test.Greeter
    end

    test "returns nil for a name only an app not in the release provides" do
      assert Rookery.provider(:absent_greeter) == nil
    end

    test "returns nil for a name a present app provides with a module not in the release" do
      assert Rookery.provider(:missing_module) == nil
    end

    test "returns nil for a name no app provides" do
      assert Rookery.provider(:nobody_provides_this) == nil
    end

    test "refuses a name two apps provide, naming both, whether or not each is in the release" do
      error = assert_raise ArgumentError, fn -> Rookery.provider(:shared) end

      assert error.message =~ ":shared"
      assert error.message =~ ":rookery (Rookery.Test.Greeter)"
      assert error.message =~ ":not_in_release (Rookery.Test.AbsentGreeter)"
    end
  end

  test "the provided module answers the host's call" do
    assert Rookery.provider(:greeter).greet("Ada") == "Hello, Ada"
  end
end
