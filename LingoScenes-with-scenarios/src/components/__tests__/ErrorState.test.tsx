import React from 'react';
import { fireEvent, render, screen } from '@testing-library/react-native';
import { ErrorState } from '@/components/ErrorState';

jest.mock('expo-haptics', () => ({
  impactAsync: jest.fn(() => Promise.resolve()),
  ImpactFeedbackStyle: { Light: 'light', Medium: 'medium', Heavy: 'heavy' },
}));

describe('ErrorState', () => {
  it('renders the default message when none is provided', () => {
    render(<ErrorState />);

    expect(screen.getByText('Something went wrong.')).toBeTruthy();
  });

  it('renders a custom message', () => {
    render(<ErrorState message="Network unavailable" />);

    expect(screen.getByText('Network unavailable')).toBeTruthy();
    expect(screen.queryByText('Something went wrong.')).toBeNull();
  });

  it('is announced as an alert', () => {
    render(<ErrorState message="Oops" />);

    expect(screen.UNSAFE_getByProps({ accessibilityRole: 'alert' })).toBeTruthy();
  });

  it('hides the retry button when onRetry is not provided', () => {
    render(<ErrorState />);

    expect(screen.queryByRole('button', { name: 'Try again' })).toBeNull();
  });

  it('shows a "Try again" button when onRetry is provided', () => {
    render(<ErrorState onRetry={jest.fn()} />);

    expect(screen.getByRole('button', { name: 'Try again' })).toBeTruthy();
  });

  it('calls onRetry when "Try again" is pressed', () => {
    const onRetry = jest.fn();
    render(<ErrorState onRetry={onRetry} />);

    fireEvent.press(screen.getByRole('button', { name: 'Try again' }));

    expect(onRetry).toHaveBeenCalledTimes(1);
  });
});
