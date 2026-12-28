// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'decryption_controller.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$DecryptionState {

 EncryptBox? get encryptBox; Cotton? get decryptedCotton; Pin? get pin; bool? get isPinValid; bool? get isLoading; String? get error;/// The note cannot be opened because its key is gone from this device.
 bool get isKeyMissing;
/// Create a copy of DecryptionState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$DecryptionStateCopyWith<DecryptionState> get copyWith => _$DecryptionStateCopyWithImpl<DecryptionState>(this as DecryptionState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as DecryptionState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is DecryptionState&&(identical(other.encryptBox, _this.encryptBox) || other.encryptBox == _this.encryptBox)&&(identical(other.decryptedCotton, _this.decryptedCotton) || other.decryptedCotton == _this.decryptedCotton)&&(identical(other.pin, _this.pin) || other.pin == _this.pin)&&(identical(other.isPinValid, _this.isPinValid) || other.isPinValid == _this.isPinValid)&&(identical(other.isLoading, _this.isLoading) || other.isLoading == _this.isLoading)&&(identical(other.error, _this.error) || other.error == _this.error)&&(identical(other.isKeyMissing, _this.isKeyMissing) || other.isKeyMissing == _this.isKeyMissing));
}


@override
int get hashCode {
  final _this = this as DecryptionState;
  return Object.hash(runtimeType,_this.encryptBox,_this.decryptedCotton,_this.pin,_this.isPinValid,_this.isLoading,_this.error,_this.isKeyMissing);
}

@override
String toString() {
  final _this = this as DecryptionState;
  return 'DecryptionState(encryptBox: ${_this.encryptBox}, decryptedCotton: ${_this.decryptedCotton}, pin: ${_this.pin}, isPinValid: ${_this.isPinValid}, isLoading: ${_this.isLoading}, error: ${_this.error}, isKeyMissing: ${_this.isKeyMissing})';
}


}

/// @nodoc
abstract mixin class $DecryptionStateCopyWith<$Res>  {
  factory $DecryptionStateCopyWith(DecryptionState value, $Res Function(DecryptionState) _then) = _$DecryptionStateCopyWithImpl;
@useResult
$Res call({
 EncryptBox? encryptBox, Cotton? decryptedCotton, Pin? pin, bool? isPinValid, bool? isLoading, String? error, bool isKeyMissing
});


$EncryptBoxCopyWith<$Res>? get encryptBox;$CottonCopyWith<$Res>? get decryptedCotton;$PinCopyWith<$Res>? get pin;

}
/// @nodoc
class _$DecryptionStateCopyWithImpl<$Res>
    implements $DecryptionStateCopyWith<$Res> {
  _$DecryptionStateCopyWithImpl(this._self, this._then);

  final DecryptionState _self;
  final $Res Function(DecryptionState) _then;

/// Create a copy of DecryptionState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? encryptBox = freezed,Object? decryptedCotton = freezed,Object? pin = freezed,Object? isPinValid = freezed,Object? isLoading = freezed,Object? error = freezed,Object? isKeyMissing = null,}) {
  return _then(DecryptionState(
encryptBox: freezed == encryptBox ? _self.encryptBox : encryptBox // ignore: cast_nullable_to_non_nullable
as EncryptBox?,decryptedCotton: freezed == decryptedCotton ? _self.decryptedCotton : decryptedCotton // ignore: cast_nullable_to_non_nullable
as Cotton?,pin: freezed == pin ? _self.pin : pin // ignore: cast_nullable_to_non_nullable
as Pin?,isPinValid: freezed == isPinValid ? _self.isPinValid : isPinValid // ignore: cast_nullable_to_non_nullable
as bool?,isLoading: freezed == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool?,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,isKeyMissing: null == isKeyMissing ? _self.isKeyMissing : isKeyMissing // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}
/// Create a copy of DecryptionState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$EncryptBoxCopyWith<$Res>? get encryptBox {
    if (_self.encryptBox == null) {
    return null;
  }

  return $EncryptBoxCopyWith<$Res>(_self.encryptBox!, (value) {
    return _then(_self.copyWith(encryptBox: value));
  });
}/// Create a copy of DecryptionState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CottonCopyWith<$Res>? get decryptedCotton {
    if (_self.decryptedCotton == null) {
    return null;
  }

  return $CottonCopyWith<$Res>(_self.decryptedCotton!, (value) {
    return _then(_self.copyWith(decryptedCotton: value));
  });
}/// Create a copy of DecryptionState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PinCopyWith<$Res>? get pin {
    if (_self.pin == null) {
    return null;
  }

  return $PinCopyWith<$Res>(_self.pin!, (value) {
    return _then(_self.copyWith(pin: value));
  });
}
}


/// Adds pattern-matching-related methods to [DecryptionState].
extension DecryptionStatePatterns on DecryptionState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _DecryptionState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _DecryptionState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _DecryptionState value)  $default,){
final _that = this;
switch (_that) {
case _DecryptionState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _DecryptionState value)?  $default,){
final _that = this;
switch (_that) {
case _DecryptionState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( EncryptBox? encryptBox,  Cotton? decryptedCotton,  Pin? pin,  bool? isPinValid,  bool? isLoading,  String? error,  bool isKeyMissing)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _DecryptionState() when $default != null:
return $default(_that.encryptBox,_that.decryptedCotton,_that.pin,_that.isPinValid,_that.isLoading,_that.error,_that.isKeyMissing);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( EncryptBox? encryptBox,  Cotton? decryptedCotton,  Pin? pin,  bool? isPinValid,  bool? isLoading,  String? error,  bool isKeyMissing)  $default,) {final _that = this;
switch (_that) {
case _DecryptionState():
return $default(_that.encryptBox,_that.decryptedCotton,_that.pin,_that.isPinValid,_that.isLoading,_that.error,_that.isKeyMissing);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( EncryptBox? encryptBox,  Cotton? decryptedCotton,  Pin? pin,  bool? isPinValid,  bool? isLoading,  String? error,  bool isKeyMissing)?  $default,) {final _that = this;
switch (_that) {
case _DecryptionState() when $default != null:
return $default(_that.encryptBox,_that.decryptedCotton,_that.pin,_that.isPinValid,_that.isLoading,_that.error,_that.isKeyMissing);case _:
  return null;

}
}

}

/// @nodoc


class _DecryptionState implements DecryptionState {
  const _DecryptionState({this.encryptBox, this.decryptedCotton, this.pin, this.isPinValid, this.isLoading, this.error, this.isKeyMissing = false});
  

@override final  EncryptBox? encryptBox;
@override final  Cotton? decryptedCotton;
@override final  Pin? pin;
@override final  bool? isPinValid;
@override final  bool? isLoading;
@override final  String? error;
/// The note cannot be opened because its key is gone from this device.
@override@JsonKey() final  bool isKeyMissing;

/// Create a copy of DecryptionState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$DecryptionStateCopyWith<_DecryptionState> get copyWith => __$DecryptionStateCopyWithImpl<_DecryptionState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _DecryptionState&&(identical(other.encryptBox, encryptBox) || other.encryptBox == encryptBox)&&(identical(other.decryptedCotton, decryptedCotton) || other.decryptedCotton == decryptedCotton)&&(identical(other.pin, pin) || other.pin == pin)&&(identical(other.isPinValid, isPinValid) || other.isPinValid == isPinValid)&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.error, error) || other.error == error)&&(identical(other.isKeyMissing, isKeyMissing) || other.isKeyMissing == isKeyMissing));
}


@override
int get hashCode {
    return Object.hash(runtimeType,encryptBox,decryptedCotton,pin,isPinValid,isLoading,error,isKeyMissing);
}

@override
String toString() {
    return 'DecryptionState(encryptBox: $encryptBox, decryptedCotton: $decryptedCotton, pin: $pin, isPinValid: $isPinValid, isLoading: $isLoading, error: $error, isKeyMissing: $isKeyMissing)';
}


}

/// @nodoc
abstract mixin class _$DecryptionStateCopyWith<$Res> implements $DecryptionStateCopyWith<$Res> {
  factory _$DecryptionStateCopyWith(_DecryptionState value, $Res Function(_DecryptionState) _then) = __$DecryptionStateCopyWithImpl;
@override @useResult
$Res call({
 EncryptBox? encryptBox, Cotton? decryptedCotton, Pin? pin, bool? isPinValid, bool? isLoading, String? error, bool isKeyMissing
});


@override $EncryptBoxCopyWith<$Res>? get encryptBox;@override $CottonCopyWith<$Res>? get decryptedCotton;@override $PinCopyWith<$Res>? get pin;

}
/// @nodoc
class __$DecryptionStateCopyWithImpl<$Res>
    implements _$DecryptionStateCopyWith<$Res> {
  __$DecryptionStateCopyWithImpl(this._self, this._then);

  final _DecryptionState _self;
  final $Res Function(_DecryptionState) _then;

/// Create a copy of DecryptionState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? encryptBox = freezed,Object? decryptedCotton = freezed,Object? pin = freezed,Object? isPinValid = freezed,Object? isLoading = freezed,Object? error = freezed,Object? isKeyMissing = null,}) {
  return _then(_DecryptionState(
encryptBox: freezed == encryptBox ? _self.encryptBox : encryptBox // ignore: cast_nullable_to_non_nullable
as EncryptBox?,decryptedCotton: freezed == decryptedCotton ? _self.decryptedCotton : decryptedCotton // ignore: cast_nullable_to_non_nullable
as Cotton?,pin: freezed == pin ? _self.pin : pin // ignore: cast_nullable_to_non_nullable
as Pin?,isPinValid: freezed == isPinValid ? _self.isPinValid : isPinValid // ignore: cast_nullable_to_non_nullable
as bool?,isLoading: freezed == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool?,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,isKeyMissing: null == isKeyMissing ? _self.isKeyMissing : isKeyMissing // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

/// Create a copy of DecryptionState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$EncryptBoxCopyWith<$Res>? get encryptBox {
    if (_self.encryptBox == null) {
    return null;
  }

  return $EncryptBoxCopyWith<$Res>(_self.encryptBox!, (value) {
    return _then(_self.copyWith(encryptBox: value));
  });
}/// Create a copy of DecryptionState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CottonCopyWith<$Res>? get decryptedCotton {
    if (_self.decryptedCotton == null) {
    return null;
  }

  return $CottonCopyWith<$Res>(_self.decryptedCotton!, (value) {
    return _then(_self.copyWith(decryptedCotton: value));
  });
}/// Create a copy of DecryptionState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PinCopyWith<$Res>? get pin {
    if (_self.pin == null) {
    return null;
  }

  return $PinCopyWith<$Res>(_self.pin!, (value) {
    return _then(_self.copyWith(pin: value));
  });
}
}

// dart format on
