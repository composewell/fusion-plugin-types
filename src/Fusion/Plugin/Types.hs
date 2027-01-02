-- |
-- Module      : Fusion.Plugin.Types
-- Copyright   : (c) 2020 Composewell Technologies
--
-- License     : BSD-3-Clause
-- Maintainer  : pranaysashank@composewell.com
-- Stability   : experimental
-- Portability : GHC
--
-- Annotations for the fusion-plugin compiler plugin, to be used with the GHC
-- @ANN@ pragma. 'Fuse' goes on a data type, and all the other annotations go
-- on a top level binding.
--
-- Type references are Template Haskell 'Name's (e.g. @''Step@), not plain
-- strings, to allow compile time checking of the names.
--
-- At most one annotation of each type is allowed per binding (attaching more
-- than one of the same type is a compile error). Annotations of different
-- types may be combined -- e.g. a binding may use both an
-- 'InspectPatternMatches' and an 'InspectConstructions' annotation to inspect
-- both positions at once.

{-# LANGUAGE DeriveDataTypeable #-}

module Fusion.Plugin.Types
  (
  -- * Making Types Fusible
    Fuse(..)

  -- * Controlling Fusion inside Bindings
  , ModifyFuse(..)

  -- * Verifying Fusion inside Bindings
  -- | Annotations to find fusion violations. Two rules hold regardless of
  -- the other conditions: a type listed in a @Forbid...@ annotation is
  -- always forbidden, and a type listed in a @Permit...@ annotation is
  -- always allowed. However, the pattern matches on the arguments of the
  -- annotated function and the constructions of its result are not
  -- reported unless the @inspect-boundaries@ plugin option is specified,
  -- even for a type in a @Forbid...@ list.
  , CheckFusion(..)
  , InspectPatternMatches(..)
  , InspectConstructions(..)
  , PermitCalls(..)
  , InspectTypeClasses(..)

  -- ** Occurrences that Do Not Have a Runtime Cost
  -- $zeroCost

  -- ** Core Size
  , MaxCoreSize(..)

  -- * Debugging Fusion
  , DumpCore(..)
  , DumpCorePasses(..)
  )
where

import Data.Data (Data)
import Language.Haskell.TH.Syntax (Name)

-- | A GHC annotation to inform the plugin to aggressively inline join points
-- that perform a case match on the constructors of the annotated type.
-- Inlining enables case-of-case transformations that would potentially
-- eliminate the constructors.
--
-- This annotation is to be used on types whose constructors are known to be
-- involved in case-of-case transformations enabling stream fusion via
-- elimination of those constructors.
--
-- It is advised to use unique types for intermediate stream state that is to
-- be annotated with 'Fuse'. If the annotated type is also used for some
-- other purpose this annotation may inline code that is not involved in stream
-- fusion and should otherwise not be inlined.
--
-- @
-- {-\# ANN type Step Fuse #-}
-- data Step s a = Yield a s | Skip s | Stop
-- @
data Fuse = Fuse
    deriving (Eq, Data)

-- | A GHC annotation attached to a specific top level binding (via an @ANN@
-- pragma on the binding, not on a type) that changes which types the plugin
-- treats as annotated with 'Fuse', but /only/ for the purpose of inlining
-- within that binding and the bindings nested in it. Fusion of the types
-- everywhere else in the module is unaffected.
--
-- 'AddFuse' adds types to the 'Fuse' types of the module, and 'IgnoreFuse'
-- removes types from them. However, 'FuseOnly' does not use the 'Fuse'
-- types of the module, but lists all the types that drive fusion inside the
-- binding. In this way, 'FuseOnly' relates to 'IgnoreFuse' as a
-- @Permit...@ list relates to a @Forbid...@ list of the inspection
-- annotations.
--
-- @
-- {-\# ANN f (AddFuse [''Local]) #-}
-- {-\# ANN g (IgnoreFuse [''Step]) #-}
-- {-\# ANN h (FuseOnly [''Local]) #-}
-- {-\# ANN k (FuseOnly []) #-}  -- no type drives fusion inside k
-- @
--
-- A type listed more than once, or an empty 'AddFuse' or 'IgnoreFuse' list,
-- is a compile error.
data ModifyFuse
    = AddFuse [Name]
    -- ^ The listed types behave as if they were annotated with 'Fuse'.
    | IgnoreFuse [Name]
    -- ^ The listed types behave as if they were not annotated with 'Fuse'.
    | FuseOnly [Name]
    -- ^ The listed types behave as if they were annotated with 'Fuse', and
    -- all other types behave as if they were not.
    deriving (Eq, Data)

-- NOTE: Unboxed types are ignored by these inspection annotations by default.
-- The @inspect-unboxed@ plugin option turns on their inclusion module-wide,
-- which is usually sufficient. For per-binding control, see the idea of an
-- InspectOptions annotation in design/inspection-annotations.md of the
-- fusion-plugin repository.

-- | A GHC annotation attached to a specific top level binding (via an @ANN@
-- pragma on the binding) that enables the fusion check for the binding:
--
-- @
-- {-\# ANN function0 CheckFusion #-}
-- @
--
-- The check reports the types that are pattern matched or constructed in the
-- binding, and the type class dictionaries that it uses. The annotations
-- 'InspectPatternMatches', 'InspectConstructions', 'InspectTypeClasses' and
-- 'PermitCalls' enable the check implicitly, without a 'CheckFusion'
-- annotation. A binding with any of these annotations is checked for all
-- three kinds of occurrences. A kind without an annotation on the binding
-- has an empty @Permit...@ list, so that all of its occurrences are
-- reported. So 'CheckFusion' is needed only for a binding that does not
-- permit anything. It is allowed together with the other annotations.
data CheckFusion = CheckFusion
    deriving (Eq, Data)

-- | A GHC annotation attached to a specific top level binding (via an @ANN@
-- pragma on the binding, not on a type) that requests a fusion report for the
-- types /pattern-matched/ (scrutinized, i.e. deconstructed in a @case@) in
-- that binding.
--
-- The list contains types, written with two single quotes, such as
-- @''Int@. A type name matches the occurrences of its type constructor. For
-- example, @''Int@ matches the boxed @Int@s, even though the report may show
-- them by their data constructor @I#@. A data family matches the
-- constructors of all of its instances.
--
-- A name that would not match anything is a compile error:
--
-- * a data constructor name, such as @'I#@;
-- * a function name, which belongs in a 'PermitCalls' annotation;
-- * a type synonym or a type family, such as @''String@; list the type that
--   it stands for, such as @''[]@;
-- * a newtype in a list of constructions;
-- * an unboxed type without the @inspect-unboxed@ plugin option.
--
-- These annotations belong on top-level bindings, so an inspection
-- annotation on the module or on a type is also a compile error.
--
-- @
-- {-\# ANN function1 (ForbidPatternMatches [''Maybe]) #-}
-- {-\# ANN function3 (PermitPatternMatches [''Int, ''IO]) #-}
-- @
--
-- The arguments of the annotated function are /boundary/ values, which
-- means that the function receives them from its caller. A pattern match
-- on an argument is unavoidable, therefore it is not reported unless the
-- @inspect-boundaries@ plugin option is specified, even for a type in a
-- @Forbid...@ list or a type annotated with 'Fuse'. Only the arguments of
-- the function itself and of its @$w@ worker are boundary values. If the
-- function is recursive, its arguments are loop state, and the matches on
-- them are reported. The matches on the arguments of nested lambdas, join
-- points and specializations are also reported.
data InspectPatternMatches
    = ForbidPatternMatches [Name]
    -- ^ Blocklist: names explicitly listed here are not allowed to occur in
    -- scrutinizing or deconstructing (pattern-match, i.e. @case@) position in
    -- the binding. When the @inspect-fused@ plugin option is enabled, types
    -- annotated with 'Fuse' are implictly added to this list.
    | PermitPatternMatches [Name]
    -- ^ Allowlist: names explicitly mentioned here are always allowed in
    -- pattern matches in the binding.
    deriving (Eq, Data)

-- | A GHC annotation attached to a specific top level binding (via an @ANN@
-- pragma on the binding, not on a type) that requests a fusion report for the
-- types /constructed/ (allocated, i.e. built up) in that binding.
--
-- The names in the list follow the rules of 'InspectPatternMatches'.
--
-- @
-- {-\# ANN function1 (ForbidConstructions [''Maybe]) #-}
-- {-\# ANN function3 (PermitConstructions [''Int, ''IO]) #-}
-- @
--
-- The result of the annotated function is a /boundary/ value, which means
-- that the function returns it to its caller. The construction of the
-- result is unavoidable, therefore it is not reported unless the
-- @inspect-boundaries@ plugin option is specified, even for a type in a
-- @Forbid...@ list or a type annotated with 'Fuse'. A construction that
-- the binding itself uses is still reported, for example one passed to a
-- call or a join point, bound by a @let@, or built inside a nested lambda.
data InspectConstructions
    = ForbidConstructions [Name]
    -- ^ Blocklist: names explicitly listed here are not allowed to occur in
    -- constructing (usually leading to allocations) position in the binding.
    -- When the @inspect-fused@ plugin option is enabled, types annotated with
    -- 'Fuse' are implictly added to this list.
    | PermitConstructions [Name]
    -- ^ Allowlist: names explicitly mentioned here are always allowed in
    -- constructing positions in the binding.
    deriving (Eq, Data)

-- | A GHC annotation attached to a specific top level binding (via an @ANN@
-- pragma on the binding) that permits the occurrences at the calls to the
-- listed functions. The names are function names, with a single quote:
--
-- @
-- {-\# ANN function4 (PermitConstructions [''FlattenState]) #-}
-- {-\# ANN function4 (PermitCalls ['hGetBuf]) #-}
-- @
--
-- A call to a function that is not inlined boxes its arguments, and the caller
-- matches on its boxed result. A function name in the list is useful when it
-- is known that, for some reason, the compiler does not inline or fuse the
-- calls to that function. The annotation permits the constructions passed to
-- the function and the matches on its result. It applies to the
-- @PermitPatternMatches@ and @PermitConstructions@ annotations of the binding,
-- including the empty lists that a binding without them has (see
-- 'CheckFusion'). The body of a listed function of the current module is not
-- inspected as a part of the binding. A @Forbid...@ list reports its types at
-- the calls too, so the annotation does not change what it reports. Other
-- occurrences of the same types in the binding are still reported. A type
-- annotated with 'Fuse' is still reported at a permitted call. The report
-- lists the occurrences at the calls to each function separately, and a
-- function without any occurrence at its calls is reported as a redundant
-- entry.
--
-- The list can contain only top-level and imported functions. A data
-- constructor name, a type name or an empty list is a compile error.
newtype PermitCalls = PermitCalls [Name]
    deriving (Eq, Data)

-- $zeroCost
--
-- With a @Permit...@ list, the occurrences that do not have a runtime cost
-- are not reported, so they need not be added to the list:
--
-- * all the occurrences in cold code, including the type classes of an
--   'InspectTypeClasses' list. /Cold code/ is code that ends by stopping the
--   program or by throwing an exception, and that is not inside a loop, a
--   lambda or a call argument. An example is an 'error' call with its
--   message and its call stack;
--
-- * the constructions of constructors without fields, such as 'True' or
--   'Nothing', which GHC does not allocate;
--
-- * the @UnsafeEquality@ matches that @unsafeCoerce@ leaves.
--
-- A type annotated with 'Fuse', and all the types of a @Forbid...@ list, are
-- reported in any of these positions.

-- | A GHC annotation attached to a specific top level binding (via an @ANN@
-- pragma on the binding) that checks for the presence or absence of type
-- classes in the optimized Core of that binding. A type class appears in Core
-- as a dictionary argument; a class that makes it to the Core is usually a
-- symptom of a dictionary that failed to specialize.
--
-- The names must be /class/ names (two single quotes, e.g. @''Num@). A data
-- constructor name, a function name or a type that is not a class is a
-- compile error.
--
-- @
-- {-\# ANN function1 (ForbidTypeClasses [''Num]) #-}
-- {-\# ANN function2 (PermitTypeClasses [''Ord, ''Eq]) #-}
-- @
data InspectTypeClasses
    = ForbidTypeClasses [Name]
    -- ^ Blocklist: report occurrences of exactly the named classes found
    -- anywhere in the Core of the binding. Any other class is fine.
    | PermitTypeClasses [Name]
    -- ^ Allowlist: report every class found in the Core of the binding except
    -- the named classes, which may appear freely.
    deriving (Eq, Data)

-- | A GHC annotation attached to a specific top level binding (via an @ANN@
-- pragma on the binding) that sets a maximum on the number of terms in the
-- optimized Core of that binding, measured after all fusion-plugin passes
-- have run. If the binding exceeds the given size the plugin reports a
-- violation.
--
-- This is useful for tracking the Core size of a hot binding: an unexpected
-- blow-up in size is often a symptom of failed fusion, runaway inlining, or
-- SpecConstr optimization blowing up.
--
-- By default (or at @-fplugin-opt=Fusion.Plugin:verbose=1@) the plugin prints
-- a message only when the size is exceeded. At @verbose=2@ and above it also
-- prints the detailed Core size of the binding regardless of whether the
-- limit is exceeded.
--
-- @
-- {-\# ANN myFunction (MaxCoreSize 1000) #-}
-- @
newtype MaxCoreSize = MaxCoreSize Int
    deriving (Eq, Data)

-- | A GHC annotation attached to a specific top level binding (via an @ANN@
-- pragma on the binding) that makes the plugin dump the optimized Core of that
-- binding, after all fusion-plugin passes have run, to a file.
--
-- The Core is written to GHC's dump directory (as set by @-dumpdir@) if one is
-- set, otherwise to a per-package subdirectory of @fusion-plugin-output@. For
-- example, a binding @myFunction@ in module @Data.Stream@ of package @my-pkg@
-- is written to @\<dump-dir\>\/Data.Stream.myFunction.dump-simpl@, or to
-- @fusion-plugin-output\/my-pkg\/Data.Stream.myFunction.dump-simpl@ when no
-- dump directory is set.
--
-- Note that the @fusion-plugin-output@ fallback directory is created in the
-- current directory from where GHC is invoked; when building with cabal that is
-- usually the directory in which the cabal file of the package resides.
--
-- This is useful for inspecting the final Core of a hot binding without having
-- to wade through the Core of the entire module.
--
-- @
-- {-\# ANN myFunction DumpCore #-}
-- @
data DumpCore = DumpCore
    deriving (Eq, Data)

-- | A GHC annotation attached to a specific top level binding (via an @ANN@
-- pragma on the binding) that makes the plugin dump the Core of that binding
-- /after every Core-to-core pass/, each to its own file. This is the
-- per-binding counterpart of the @dump-core@ plugin option: whereas
-- @dump-core@ dumps the Core of the /whole module/ after each pass,
-- 'DumpCorePasses' dumps only the annotated binding (and the closure of top
-- level bindings it reaches).
--
-- The files are written to the same directory and with the same
-- @\<module\>.@ prefix as the 'DumpCore' annotation output -- GHC's dump
-- directory (as set by @-dumpdir@) if one is set, otherwise a per-package
-- subdirectory of @fusion-plugin-output@ -- so all of a module's fusion-plugin
-- dumps cluster together under one prefix. Each file is named
-- @\<module\>.\<binder\>.\<NN-pass\>.dump-simpl@, where the per-pass suffix (a
-- two digit pass counter and the pass name) is the same one the @dump-core@
-- option uses for its per-pass files. For example, a binding @myFunction@ in
-- module @Data.Stream@ of package @my-pkg@ produces one file per pass:
--
-- @
-- -- with @-dumpdir dir@:
-- dir\/Data.Stream.myFunction.00-Initial.dump-simpl
-- dir\/Data.Stream.myFunction.01-After-...\.dump-simpl
-- ...
-- -- otherwise:
-- fusion-plugin-output\/my-pkg\/Data.Stream.myFunction.00-Initial.dump-simpl
-- ...
-- @
--
-- This is useful for understanding how the Core of a single binding evolves
-- across the optimizer pipeline, without wading through the Core of the entire
-- module at every pass.
--
-- @
-- {-\# ANN myFunction DumpCorePasses #-}
-- @
data DumpCorePasses = DumpCorePasses
    deriving (Eq, Data)
