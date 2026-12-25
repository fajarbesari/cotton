// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'dashboard_controller.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$DashboardState {

 int? get amount; int? get destroyed; int? get waiting; int? get importance; EncryptBox? get last; bool get isLoading; String? get error; bool get hasLoaded;
/// Create a copy of DashboardState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$DashboardStateCopyWith<DashboardState> get copyWith => _$DashboardStateCopyWithImpl<DashboardState>(this as DashboardState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as DashboardState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is DashboardState&&(identical(other.amount, _this.amount) || other.amount == _this.amount)&&(identical(other.destroyed, _this.destroyed) || other.destroyed == _this.destroyed)&&(identical(other.waiting, _this.waiting) || other.waiting == _this.waiting)&&(identical(other.importance, _this.importance) || other.importance == _this.importance)&&(identical(other.last, _this.last) || other.last == _this.last)&&(identical(other.isLoading, _this.isLoading) || other.isLoading == _this.isLoading)&&(identical(other.error, _this.error) || other.error == _this.error)&&(identical(other.hasLoaded, _this.hasLoaded) || other.hasLoaded == _this.hasLoaded));
}


@override
int get hashCode {
  final _this = this as DashboardState;
  return Object.hash(runtimeType,_this.amount,_this.destroyed,_this.waiting,_this.importance,_this.last,_this.isLoading,_this.error,_this.hasLoaded);
}

@override
String toString() {
  final _this = this as DashboardState;
  return 'DashboardState(amount: ${_this.amount}, destroyed: ${_this.destroyed}, waiting: ${_this.waiting}, importance: ${_this.importance}, last: ${_this.last}, isLoading: ${_this.isLoading}, error: ${_this.error}, hasLoaded: ${_this.hasLoaded})';
}


}

/// @nodoc
abstract mixin class $DashboardStateCopyWith<$Res>  {
  factory $DashboardStateCopyWith(DashboardState value, $Res Function(DashboardState) _then) = _$DashboardStateCopyWithImpl;
@useResult
$Res call({
 int? amount, int? destroyed, int? waiting, int? importance, EncryptBox? last, bool isLoading, String? error, bool hasLoaded
});


$EncryptBoxCopyWith<$Res>? get last;

}
/// @nodoc
class _$DashboardStateCopyWithImpl<$Res>
    implements $DashboardStateCopyWith<$Res> {
  _$DashboardStateCopyWithImpl(this._self, this._then);

  final DashboardState _self;
  final $Res Function(DashboardState) _then;

/// Create a copy of DashboardState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? amount = freezed,Object? destroyed = freezed,Object? waiting = freezed,Object? importance = freezed,Object? last = freezed,Object? isLoading = null,Object? error = freezed,Object? hasLoaded = null,}) {
  return _then(DashboardState(
amount: freezed == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int?,destroyed: freezed == destroyed ? _self.destroyed : destroyed // ignore: cast_nullable_to_non_nullable
as int?,waiting: freezed == waiting ? _self.waiting : waiting // ignore: cast_nullable_to_non_nullable
as int?,importance: freezed == importance ? _self.importance : importance // ignore: cast_nullable_to_non_nullable
as int?,last: freezed == last ? _self.last : last // ignore: cast_nullable_to_non_nullable
as EncryptBox?,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,hasLoaded: null == hasLoaded ? _self.hasLoaded : hasLoaded // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}
/// Create a copy of DashboardState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$EncryptBoxCopyWith<$Res>? get last {
    if (_self.last == null) {
    return null;
  }

  return $EncryptBoxCopyWith<$Res>(_self.last!, (value) {
    return _then(_self.copyWith(last: value));
  });
}
}


/// Adds pattern-matching-related methods to [DashboardState].
extension DashboardStatePatterns on DashboardState {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _DashboardState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _DashboardState() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _DashboardState value)  $default,){
final _that = this;
switch (_that) {
case _DashboardState():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _DashboardState value)?  $default,){
final _that = this;
switch (_that) {
case _DashboardState() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int? amount,  int? destroyed,  int? waiting,  int? importance,  EncryptBox? last,  bool isLoading,  String? error,  bool hasLoaded)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _DashboardState() when $default != null:
return $default(_that.amount,_that.destroyed,_that.waiting,_that.importance,_that.last,_that.isLoading,_that.error,_that.hasLoaded);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int? amount,  int? destroyed,  int? waiting,  int? importance,  EncryptBox? last,  bool isLoading,  String? error,  bool hasLoaded)  $default,) {final _that = this;
switch (_that) {
case _DashboardState():
return $default(_that.amount,_that.destroyed,_that.waiting,_that.importance,_that.last,_that.isLoading,_that.error,_that.hasLoaded);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int? amount,  int? destroyed,  int? waiting,  int? importance,  EncryptBox? last,  bool isLoading,  String? error,  bool hasLoaded)?  $default,) {final _that = this;
switch (_that) {
case _DashboardState() when $default != null:
return $default(_that.amount,_that.destroyed,_that.waiting,_that.importance,_that.last,_that.isLoading,_that.error,_that.hasLoaded);case _:
  return null;

}
}

}

/// @nodoc


class _DashboardState implements DashboardState {
  const _DashboardState({this.amount, this.destroyed, this.waiting, this.importance, this.last, this.isLoading = false, this.error, this.hasLoaded = false});
  

@override final  int? amount;
@override final  int? destroyed;
@override final  int? waiting;
@override final  int? importance;
@override final  EncryptBox? last;
@override@JsonKey() final  bool isLoading;
@override final  String? error;
@override@JsonKey() final  bool hasLoaded;

/// Create a copy of DashboardState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$DashboardStateCopyWith<_DashboardState> get copyWith => __$DashboardStateCopyWithImpl<_DashboardState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _DashboardState&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.destroyed, destroyed) || other.destroyed == destroyed)&&(identical(other.waiting, waiting) || other.waiting == waiting)&&(identical(other.importance, importance) || other.importance == importance)&&(identical(other.last, last) || other.last == last)&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.error, error) || other.error == error)&&(identical(other.hasLoaded, hasLoaded) || other.hasLoaded == hasLoaded));
}


@override
int get hashCode {
    return Object.hash(runtimeType,amount,destroyed,waiting,importance,last,isLoading,error,hasLoaded);
}

@override
String toString() {
    return 'DashboardState(amount: $amount, destroyed: $destroyed, waiting: $waiting, importance: $importance, last: $last, isLoading: $isLoading, error: $error, hasLoaded: $hasLoaded)';
}


}

/// @nodoc
abstract mixin class _$DashboardStateCopyWith<$Res> implements $DashboardStateCopyWith<$Res> {
  factory _$DashboardStateCopyWith(_DashboardState value, $Res Function(_DashboardState) _then) = __$DashboardStateCopyWithImpl;
@override @useResult
$Res call({
 int? amount, int? destroyed, int? waiting, int? importance, EncryptBox? last, bool isLoading, String? error, bool hasLoaded
});


@override $EncryptBoxCopyWith<$Res>? get last;

}
/// @nodoc
class __$DashboardStateCopyWithImpl<$Res>
    implements _$DashboardStateCopyWith<$Res> {
  __$DashboardStateCopyWithImpl(this._self, this._then);

  final _DashboardState _self;
  final $Res Function(_DashboardState) _then;

/// Create a copy of DashboardState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? amount = freezed,Object? destroyed = freezed,Object? waiting = freezed,Object? importance = freezed,Object? last = freezed,Object? isLoading = null,Object? error = freezed,Object? hasLoaded = null,}) {
  return _then(_DashboardState(
amount: freezed == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int?,destroyed: freezed == destroyed ? _self.destroyed : destroyed // ignore: cast_nullable_to_non_nullable
as int?,waiting: freezed == waiting ? _self.waiting : waiting // ignore: cast_nullable_to_non_nullable
as int?,importance: freezed == importance ? _self.importance : importance // ignore: cast_nullable_to_non_nullable
as int?,last: freezed == last ? _self.last : last // ignore: cast_nullable_to_non_nullable
as EncryptBox?,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,hasLoaded: null == hasLoaded ? _self.hasLoaded : hasLoaded // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

/// Create a copy of DashboardState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$EncryptBoxCopyWith<$Res>? get last {
    if (_self.last == null) {
    return null;
  }

  return $EncryptBoxCopyWith<$Res>(_self.last!, (value) {
    return _then(_self.copyWith(last: value));
  });
}
}

// dart format on
